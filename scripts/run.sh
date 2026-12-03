#!/usr/bin/env bash
# run.sh — 在容器内启动 DIVE 仿真

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${REPO_ROOT:-$(realpath "$SCRIPT_DIR/..")}"
IMAGE_TAG="${IMAGE_TAG:-dive:noetic}"
WORKSPACE="$REPO_ROOT/dive"
LAUNCH_PKG="exploration_manager"
LAUNCH_FILE="swarm_exploration.launch"

usage() {
    printf '%s\n' \
        '用法:' \
        '  ./scripts/run.sh                       # 0-单机完整探索（默认）' \
        '  ./scripts/run.sh expl_task:=1          # 1-单机部分探索' \
        '  ./scripts/run.sh map_name:=office2.pcd # 选择地图（office/office2/office3/pillar）'
}

case "${1:-}" in
    -h|--help) usage; exit 0 ;;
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

# 运行日志：logs/YYYYMMDD_NNNN.log
LOG_DIR="$REPO_ROOT/logs"
mkdir -p "$LOG_DIR"
LOG_DATE="$(date +%Y%m%d)"
LOG_SEQ=1
while :; do
    LOG_FILE="$(printf '%s/%s_%04d.log' "$LOG_DIR" "$LOG_DATE" "$LOG_SEQ")"
    [ -e "$LOG_FILE" ] || break
    LOG_SEQ=$((LOG_SEQ + 1))
done
{
    echo "=== DIVE run: $(date '+%F %T') ==="
    echo "=== command: $0 $* ==="
    echo "=== image: $IMAGE_TAG ==="
} >> "$LOG_FILE"

DOCKER_TTY=()
if [ -t 0 ] && [ -t 1 ]; then
    DOCKER_TTY=(-it -e "TERM=${TERM:-xterm-256color}")
fi

exec > >(tee -a "$LOG_FILE") 2>&1
echo "==> 日志: $LOG_FILE"

# 外部参数：map_name:=<name>、expl_task:=0|1；expl_method 固定 Proposed
EXPL_TASK=0
MAP_NAME="office.pcd"
for arg in "$@"; do
    case "$arg" in
        map_name:=*) MAP_NAME="${arg#map_name:=}" ;;
        expl_task:=*)
            EXPL_TASK="${arg#expl_task:=}"
            case "$EXPL_TASK" in
                0|1) ;;
                *)
                    echo "错误: expl_task 只支持 0 或 1（2 暂不使用）" >&2
                    exit 1
                    ;;
            esac
            ;;
    esac
done

case "$MAP_NAME" in
    office.pcd)  BOX_MIN_X=-8;  BOX_MIN_Y=-15; BOX_MAX_X=8;  BOX_MAX_Y=15 ;;
    office2.pcd) BOX_MIN_X=-10; BOX_MIN_Y=-10; BOX_MAX_X=10; BOX_MAX_Y=10 ;;
    office3.pcd) BOX_MIN_X=-10; BOX_MIN_Y=-15; BOX_MAX_X=10; BOX_MAX_Y=15 ;;
    pillar.pcd)  BOX_MIN_X=-7;  BOX_MIN_Y=-15; BOX_MAX_X=7;  BOX_MAX_Y=15 ;;
    *)
        echo "错误: 未知地图 '$MAP_NAME'；可选: office.pcd / office2.pcd / office3.pcd / pillar.pcd" >&2
        exit 1
        ;;
esac

[ -f "$WORKSPACE/src/uav_simulator/map_generator/resource/$MAP_NAME" ] || {
    echo "错误: 找不到地图文件 $MAP_NAME" >&2
    exit 1
}

LAUNCH_ARGS=(
    map_name:="$MAP_NAME"
    box_min_x:="$BOX_MIN_X"
    box_min_y:="$BOX_MIN_Y"
    box_min_z:=0
    box_max_x:="$BOX_MAX_X"
    box_max_y:="$BOX_MAX_Y"
    box_max_z:=2
    expl_task:="$EXPL_TASK"
    expl_method:=0
)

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
    echo "警告: 没有 DISPLAY，RViz 可能无法显示" >&2
fi

CMD=(roslaunch "$LAUNCH_PKG" "$LAUNCH_FILE")
CMD+=("${LAUNCH_ARGS[@]+"${LAUNCH_ARGS[@]}"}")
echo "==> 启动 ${CMD[*]}"

# 运行程序
docker run --rm \
    "${DOCKER_TTY[@]+"${DOCKER_TTY[@]}"}" \
    --network host \
    --user "$(id -u):$(id -g)" \
    -e HOME=/tmp \
    -e USER="$(id -un)" \
    -e LOGNAME="$(id -un)" \
    "${DOCKER_GUI[@]+"${DOCKER_GUI[@]}"}" \
    -v "$WORKSPACE:/workspace/dive" \
    -w /workspace/dive \
    "$IMAGE_TAG" \
    "${CMD[@]}"
