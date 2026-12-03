# DIVE

DIVE is a ROS 1 Noetic catkin workspace for multi-UAV swarm exploration and quadrotor simulation. The `swarm_exploration` packages provide frontier exploration, region division, kinodynamic search and B-spline trajectory optimization; the `uav_simulator` packages provide SO3 dynamics, control, local sensing and map generation. The full workflow runs inside Docker.

## Installation

```bash
git clone https://github.com/ZhaoQiiiii/DIVE.git
cd DIVE

bash scripts/build_docker.sh   # build the dive:noetic image
bash scripts/build.sh          # catkin build inside the container
```

## Scripts

| Script | Purpose | Common options |
|---|---|---|
| `scripts/build_docker.sh` | Build the `dive:noetic` image | `--no-proxy` |
| `scripts/build.sh` | Run `catkin build` in the container | package names, `--rebuild`, `--clean` |
| `scripts/run.sh` | Launch `swarm_exploration.launch` with RViz | `map_name:=...`, `expl_task:=0`, `expl_task:=1` |

## Usage

`swarm_exploration.launch` starts map generation, the exploration nodes and RViz. `scripts/run.sh` accepts two parameters:

| Parameter | Default | Values |
|---|---|---|
| `expl_task` | `0` | `0`: single-drone full exploration; `1`: single-drone partial exploration |
| `map_name` | `office.pcd` | `office.pcd`, `office2.pcd`, `office3.pcd`, `pillar.pcd` |


```bash
bash scripts/run.sh                         # office.pcd, task 0, Proposed
bash scripts/run.sh expl_task:=1            # partial exploration
bash scripts/run.sh map_name:=office2.pcd   # select a map
bash scripts/run.sh expl_task:=0 map_name:=pillar.pcd
```

## Repository structure

```text
DIVE/
├── dive/
│   └── src/
│       ├── MARSIM/                  # vendored LiDAR simulator (GPLv2; only local_sensing built)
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
└── scripts/                 # build_docker.sh / build.sh / run.sh
```
