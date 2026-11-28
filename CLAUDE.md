# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

DIVE is a ROS 1 Noetic catkin workspace for multi-UAV swarm exploration and quadrotor simulation. All sources live under `dive/src/`; the host has no ROS installation, so every build and run goes through Docker (`docker/Dockerfile`, image `dive:noetic`). User-facing usage is in `README.md`; this file covers development.

## Commands

Run from the repo root on the host.

```bash
bash scripts/build_docker.sh          # build/rebuild the dive:noetic image
bash scripts/build.sh                 # catkin build all packages in the container
bash scripts/build.sh plan_manage     # build one package and its dependencies
bash scripts/build.sh --rebuild       # clean build/ and devel/, then full build
bash scripts/build.sh --clean         # remove build/ and devel/ only
bash scripts/run.sh                   # swarm_exploration.launch + RViz
bash scripts/run.sh expl_task:=2      # air-ground cooperative exploration
bash scripts/run.sh rviz:=false       # no RViz
bash scripts/run.sh --shell           # interactive shell in the container
```

- The container mounts the repo at `/workspace/dive` and runs as the host UID, so `dive/build/`, `dive/devel/` and `dive/logs/` appear on the host.
- `IMAGE_TAG` (default `dive:noetic`), `CMAKE_BUILD_TYPE` (default `Release`) and `BUILD_JOBS` override the defaults; without `BUILD_JOBS` parallelism is capped at 4.
- Anything catkin-related by hand: `bash scripts/run.sh --shell`, then `cd /workspace/dive` (the image entrypoint already sources ROS and `devel/setup.bash`).
- Tests: only `uav_utils` has an enabled gtest (the `so3_control` and `odom_visualization` test blocks are commented out). Build it with `bash scripts/build.sh uav_utils`, then run `catkin test uav_utils` inside the container.
- Formatting: `dive/src/swarm_exploration/.clang-format` (Google-based, 100 columns, 2-space indent) governs the swarm stack.

## Architecture

### Runtime graph (default simulation)

- `map_generator/map_pub` loads `map_generator/resource/<map_name>.pcd` (`office`, `office2`, `office3`, `pillar`) and publishes the global cloud; `local_sensing`'s `pcl_render_node_$i` raycasts it into per-drone depth images and clouds.
- Per drone `$i`, `exploration_node_$i` (`exploration_manager`) is the brain: `FastExplorationFSM` runs a 100 Hz timer over `INIT → WAIT_TRIGGER → PLAN_TRAJ → PUB_TRAJ → EXEC_TRAJ → IDLE/FINISH` (ground agents also use `WAIT_DRONE`). It calls `FastExplorationManager` (`fast_exploration_manager.cpp`, shared state in `expl_data.h`), which picks viewpoints through `active_perception` (`HGrid` partition, `FrontierFinder`, `Division`/`MultiDivManager`, `HeadingPlanner`) and hands them to `plan_manage`'s `FastPlannerManager` (`KinodynamicAstar` → optional `TopologyPRM` → `BsplineOptimizer` → `NonUniformBspline`).
- `exploration_node_$i` publishes `bspline_$i`; `traj_server_$i` (`plan_manage`) samples the spline into `/planning/pos_cmd_$i`.
- Light simulator (`simulator_light.xml`, the default): `poscmd_2_odom_$i` integrates position commands into `/state_ukf/odom_$i`; `odom_visualization` draws the drones. The full SO3 stack (`so3_quadrotor_simulator` + `so3_control` + `so3_disturbance_generator`, see `so3_quadrotor_simulator/launch/simulator.launch`) is not wired into `swarm_exploration.launch`.
- Exploration starts when `/move_base_simple/goal` is published (RViz "2D Nav Goal"). Without that trigger the FSM stays in `WAIT_TRIGGER`.
- `expl_task`: `0` single-drone full exploration, `1` single-drone partial (`complete_expl:=false`), `2` air-ground (adds drone 2 with `is_drone:=false`).
- `expl_method` is read in `fast_exploration_fsm.cpp`: `0` Proposed (`planExploreDrone`/`planExploreGround`), `1` Classic, `2` FUEL, `3` RACER. Only RACER enables the `/swarm_expl/*`, `/planning/swarm_traj*` and `/swarm_expl/hgrid` topics and the pair-optimization timers.

### Swarm coordination

Each drone runs its own full stack; coordination is topic-based:
- `plan_env/MultiMapManager` shares occupancy chunks (`/multi_map_manager/chunk_stamps`, `/multi_map_manager/chunk_data`).
- `active_perception/MultiDivManager` shares space division (`/multi_div_manager/divison_data` — the `divison` typo is in the topic names and remaps) and grid tours (`/swarm_expl/hgrid`, `/swarm_expl/grid_tour`).
- `lkh_tsp_solver`/`lkh_mtsp_solver` are LKH solvers (services `SolveTSP`, `SolveMTSP`) launched as per-drone `mtsp_node` processes that order candidate viewpoints; resource files live in `utils/*/resource`.

Remap convention: every per-drone topic is defined in `single_drone_planner.xml` / `single_drone_exploration.xml` with a `_$drone_id` suffix, then swarm topics are remapped to one shared name so all drone nodes meet on it. When adding a per-drone topic, do both, or drones will collide on the shared topic.

### Package layout

- `swarm_exploration/` (11 packages): `active_perception`, `bspline`, `bspline_opt`, `exploration_manager` (missions, FSM, TSP orchestration), `path_searching` (kino A*, topo PRM), `plan_env` (SDF/EDT map, multi-map), `plan_manage` (Fast-Planner planner manager and `traj_server`), `poly_traj`, `traj_utils`, `utils/` (LKH solvers).
- `uav_simulator/` (15 packages): SO3 dynamics and control (`so3_quadrotor_simulator`, `so3_control`, `so3_disturbance_generator`), `local_sensing`, `map_generator`, `poscmd_2_odom`, and `Utils/` (messages, visualization, helpers).

`plan_manage`, `plan_env`, `bspline_opt` derive from Fast-Planner; the exploration strategies follow FUEL and RACER (see the package READMEs).

### Conventions and gotchas

- Almost every tunable lives inline in the launch files — there are no planner YAMLs; the exceptions are `local_sensing/params/camera.yaml` and `lidar.yaml`. Change planner parameters in `single_drone_planner.xml` unless a launch arg already exposes them.
- The exploration node uses a private NodeHandle, so parameter names are `fsm/...`, `exploration/...`, `partitioning/...`, `frontier/...`, `sdf_map/...`, `manager/...`, `search/...`, `optimization/...`, `bspline/...`.
- The Dockerfile builds NLopt 2.7.1 into `/usr/local` because `bspline_opt` hardcodes that path; it also needs network access for apt/wget, and `scripts/build_docker.sh` picks up `HTTP_PROXY`, `http_proxy` or `127.0.0.1:7890`.
- Swarm packages set `CMAKE_CXX_STANDARD 14`; planner code is in namespace `fast_planner` with trailing-underscore members (`state_`) and CamelCase classes.
- `dive/` is the catkin workspace root, not the repo root — catkin commands must run with cwd `/workspace/dive`.
- `exploration_manager/result/` holds TSP/process logs written during runs; check whether a file is meant to be tracked before adding new run artifacts.
