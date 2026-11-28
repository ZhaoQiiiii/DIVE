# DIVE

DIVE is a ROS 1 Noetic catkin workspace for multi-UAV swarm exploration and quadrotor simulation. The `swarm_exploration` packages coordinate frontier exploration across several drones, including an air-ground cooperative mode, while the `uav_simulator` packages provide SO3 quadrotor dynamics, control, sensing and map generation so a full mission can run in simulation. The build and run flow is containerized: one Docker image carries ROS Noetic and the system dependencies, and three scripts drive image build, catkin build and simulation launch.

## Introduction

`exploration_manager` is the mission entry point: `swarm_exploration.launch` starts map generation, the exploration nodes and RViz, and selects a single-drone full exploration, a single-drone partial exploration or an air-ground cooperative task, with four exploration methods (Proposed, Classic, FUEL and RACER). `active_perception` divides free space into regions and tracks frontiers, `plan_env` maintains the occupancy and distance-field environment, `path_searching` provides kinodynamic search, and `bspline_opt`, `poly_traj` and `plan_manage` build and refine the flown trajectory. The `uav_simulator` packages supply the simulated quadrotor, its controller, disturbance generation, local sensing and the map generator used by the launch files.

## Requirements

- Docker, used by all three scripts to build and run the workspace.
- ROS Noetic, PCL, OpenCV, Eigen, Armadillo and NLopt 2.7.1 are installed by `docker/Dockerfile` (Ubuntu 20.04 base), so no ROS setup is needed on the host.
- A display or X11 forwarding for RViz; `scripts/run.sh` adds `rviz:=false` automatically when `DISPLAY` is unset.

## Installation

```bash
git clone https://github.com/ZhaoQiiiii/DIVE.git
cd DIVE

bash scripts/build_docker.sh   # build the dive:noetic image
bash scripts/build.sh          # catkin build inside the container
```

Update:

```bash
git pull --ff-only
bash scripts/build.sh
```

`scripts/build.sh` compiles every package by default; pass package names to build a subset and their dependencies, `--rebuild` to clean then rebuild, or `--clean` to only remove `build/` and `devel/`. Set `IMAGE_TAG` to use another image tag (default `dive:noetic`).

## Usage

```bash
bash scripts/run.sh                    # swarm_exploration.launch with RViz
bash scripts/run.sh expl_task:=2       # air-ground cooperative exploration
bash scripts/run.sh expl_method:=2     # 0 Proposed, 1 Classic, 2 FUEL, 3 RACER
bash scripts/run.sh rviz:=false        # run without RViz
bash scripts/run.sh --shell            # interactive shell in the container
```

Arguments after the script name are forwarded to `roslaunch exploration_manager swarm_exploration.launch`. `expl_task` selects `0` single-drone full exploration, `1` single-drone partial exploration or `2` air-ground cooperative exploration; `map_name` (default `office.pcd`), `coverage_rate_thr` (default `0.50`) and the map bounding box are also exposed as launch arguments. `rviz_config:=<host path>` mounts an existing RViz config from the host into the container.

## Structure

```text
DIVE/
├── dive/
│   └── src/
│       ├── swarm_exploration/       # 11 packages: cooperative exploration and local planning
│       │   ├── exploration_manager/ # mission launch files (swarm_exploration.launch)
│       │   ├── active_perception/   # region division, frontier detection, heading planning
│       │   ├── plan_env/            # occupancy and distance-field environment
│       │   ├── path_searching/      # kinodynamic path search
│       │   ├── bspline_opt/         # B-spline trajectory optimization
│       │   ├── bspline/             # B-spline trajectory representation
│       │   ├── poly_traj/           # polynomial trajectory utilities
│       │   ├── plan_manage/         # replanning management
│       │   ├── traj_utils/          # planning visualization and message handling
│       │   └── utils/               # LKH TSP and MTSP solvers
│       └── uav_simulator/           # 15 packages: SO3 dynamics, control, sensing, maps
│           ├── so3_quadrotor_simulator/   # quadrotor dynamics simulator
│           ├── so3_control/               # SO3 controller
│           ├── so3_disturbance_generator/ # disturbance generation
│           ├── local_sensing/             # simulated sensing
│           ├── map_generator/             # map generation
│           ├── poscmd_2_odom/             # position command to odometry
│           └── Utils/                     # messages, visualization, helpers
├── docker/                  # Dockerfile (Ubuntu 20.04 + ROS Noetic)
├── scripts/                 # build_docker.sh / build.sh / run.sh
└── misc/                    # demo gifs (map creation)
```
