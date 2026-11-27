#!/usr/bin/env bash
# run.sh — 在容器内启动 DIVE 仿真
#
# 用法:
#   ./scripts/run.sh                       # 启动 swarm_exploration.launch（含 RViz）
#   ./scripts/run.sh expl_task:=2          # 透传参数给 roslaunch
#   ./scripts/run.sh rviz:=false           # 关闭 RViz
#   ./scripts/run.sh rviz_config:=/path/to/custom.rviz
#   ./scripts/run.sh --shell               # 进入容器交互 shell
#   IMAGE_TAG=dive:noetic ./scripts/run.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${REPO_ROOT:-$(realpath "$SCRIPT_DIR/..")}"
IMAGE_TAG="${IMAGE_TAG:-dive:noetic}"
WORKSPACE="$REPO_ROOT/dive"
LAUNCH_PKG="exploration_manager"
LAUNCH_FILE="swarm_exploration.launch"

usage() {
    sed -n '/^# 用法:/,/^$/p' "$0" | sed 's/^# \{0,1\}//'
}

SHELL_MODE=0
case "${1:-}" in
    -h|--help) usage; exit 0 ;;
    --shell)   SHELL_MODE=1; shift ;;
esac

[ -d "$WORKSPACE/src" ] || { echo "错误: 找不到 $WORKSPACE/src" >&2; exit 1; }
[ -f "$WORKSPACE/src/swarm_exploration/$LAUNCH_PKG/launch/$LAUNCH_FILE" ] || {
    echo "错误: 找不到启动文件 $LAUNCH_FILE" >&2
    exit 1
}
if [ ! -e "$WORKSPACE/devel/setup.bash" ] && [ ! -L "$WORKSPACE/devel/setup.bash" ]; then
    echo "错误: 工作空间还没编译，请先运行 scripts/build.sh" >&2
    exit 1
fi
command -v docker >/dev/null 2>&1 || { echo "错误: 没有可用的 docker" >&2; exit 1; }
docker image inspect "$IMAGE_TAG" >/dev/null 2>&1 || {
    echo "错误: 找不到镜像 $IMAGE_TAG，请先运行 scripts/build_docker.sh" >&2
    exit 1
}

# 只有在终端里才分配 TTY；--shell 必须交互运行
DOCKER_TTY=()
if [ -t 0 ] && [ -t 1 ]; then
    DOCKER_TTY=(-it -e "TERM=${TERM:-xterm-256color}")
elif [ "$SHELL_MODE" -eq 1 ]; then
    echo "错误: --shell 需要交互式终端" >&2
    exit 1
fi

# rviz_config:=<宿主机路径>：把外部配置文件挂进容器，并改成绝对路径
LAUNCH_ARGS=()
EXTRA_MOUNTS=()
has_rviz_arg=0
for arg in "$@"; do
    case "$arg" in
        rviz:=*)
            has_rviz_arg=1
            LAUNCH_ARGS+=("$arg")
            ;;
        rviz_config:=*)
            cfg="${arg#rviz_config:=}"
            if [ -f "$cfg" ]; then
                cfg_abs="$(realpath "$cfg")"
                LAUNCH_ARGS+=("rviz_config:=$cfg_abs")
                EXTRA_MOUNTS+=(-v "$cfg_abs:$cfg_abs:ro")
            else
                LAUNCH_ARGS+=("$arg")
            fi
            ;;
        *)
            LAUNCH_ARGS+=("$arg")
            ;;
    esac
done

# X11 / RViz
DOCKER_GUI=()
if [ -n "${DISPLAY:-}" ]; then
    DOCKER_GUI=(-e "DISPLAY=$DISPLAY" -e QT_X11_NO_MITSHM=1 -v /tmp/.X11-unix:/tmp/.X11-unix:rw)
    XAUTH="${XAUTHORITY:-$HOME/.Xauthority}"
    if [ -f "$XAUTH" ]; then
        DOCKER_GUI+=(-e XAUTHORITY=/tmp/.Xauthority -v "$XAUTH:/tmp/.Xauthority:ro")
    fi
    if [ ! -s "$XAUTH" ]; then
        echo "提示: $XAUTH 为空；若 RViz 连不上 X，请先在宿主机执行 xhost +local:" >&2
    fi
else
    if [ "$has_rviz_arg" -eq 0 ]; then
        LAUNCH_ARGS+=(rviz:=false)
        echo "警告: 没有 DISPLAY，已自动添加 rviz:=false" >&2
    else
        echo "警告: 没有 DISPLAY，RViz 可能无法显示" >&2
    fi
fi

if [ "$SHELL_MODE" -eq 1 ]; then
    echo "==> 进入容器 $IMAGE_TAG"
    CMD=(bash)
else
    CMD=(roslaunch "$LAUNCH_PKG" "$LAUNCH_FILE")
    CMD+=("${LAUNCH_ARGS[@]+"${LAUNCH_ARGS[@]}"}")
    echo "==> 启动 ${CMD[*]}"
fi

# 以宿主 UID 运行，避免容器内产生的文件变成 root 所有；
# HOME 指到容器内 /tmp，供 ROS / catkin 写日志。
docker run --rm \
    "${DOCKER_TTY[@]+"${DOCKER_TTY[@]}"}" \
    --network host \
    --user "$(id -u):$(id -g)" \
    -e HOME=/tmp \
    -e USER="$(id -un)" \
    -e LOGNAME="$(id -un)" \
    "${DOCKER_GUI[@]+"${DOCKER_GUI[@]}"}" \
    "${EXTRA_MOUNTS[@]+"${EXTRA_MOUNTS[@]}"}" \
    -v "$WORKSPACE:/workspace/dive" \
    -w /workspace/dive \
    "$IMAGE_TAG" \
    "${CMD[@]}"
