#!/usr/bin/env bash
# build.sh — 在容器内用 catkin build 编译 dive 工作空间
#
# 用法:
#   ./scripts/build.sh                    # 增量编译全部包
#   ./scripts/build.sh plan_manage        # 只编译指定包及其依赖
#   ./scripts/build.sh --rebuild          # 清理 build/devel 后全量编译
#   ./scripts/build.sh --clean            # 只清理 build/devel
#   IMAGE_TAG=dive:noetic CMAKE_BUILD_TYPE=Debug BUILD_JOBS=2 ./scripts/build.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${REPO_ROOT:-$(realpath "$SCRIPT_DIR/..")}"
IMAGE_TAG="${IMAGE_TAG:-dive:noetic}"
WORKSPACE="$REPO_ROOT/dive"
BUILD_TYPE="${CMAKE_BUILD_TYPE:-Release}"

usage() {
    sed -n '/^# 用法:/,/^$/p' "$0" | sed 's/^# \{0,1\}//'
}

MODE=build
PACKAGES=()
while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)  usage; exit 0 ;;
        --clean)    MODE=clean; shift ;;
        --rebuild)  MODE=rebuild; shift ;;
        --)         shift; PACKAGES+=("$@"); break ;;
        -*)         echo "错误: 未知参数 $1" >&2; usage >&2; exit 2 ;;
        *)          PACKAGES+=("$1"); shift ;;
    esac
done

[ -d "$WORKSPACE/src" ] || { echo "错误: 找不到 $WORKSPACE/src" >&2; exit 1; }

if [ "$MODE" != "clean" ]; then
    command -v docker >/dev/null 2>&1 || { echo "错误: 没有可用的 docker" >&2; exit 1; }
    docker image inspect "$IMAGE_TAG" >/dev/null 2>&1 || {
        echo "错误: 找不到镜像 $IMAGE_TAG，请先运行 scripts/build_docker.sh" >&2
        exit 1
    }
fi

clean_workspace() {
    echo "==> 清理 $WORKSPACE/{build,devel}"
    rm -rf "$WORKSPACE/build" "$WORKSPACE/devel"
    rm -rf "$WORKSPACE/.catkin_tools/profiles/default/packages"
}

if [ "$MODE" = "clean" ] || [ "$MODE" = "rebuild" ]; then
    clean_workspace
fi
if [ "$MODE" = "clean" ]; then
    exit 0
fi

# ======== 并行度 ========
# 参考 ZeroSim：读 cgroup 内存/CPU 上限，每任务按 2500MB 估算，取较小值；
# 本仓库编译内存占用较高，上限 4；BUILD_JOBS 可覆盖。
get_mem_limit_mb() {
    if [ -r /sys/fs/cgroup/memory.max ]; then
        # cgroup v2（字节，"max" 表示无限制）
        awk '{ if ($1 == "max") print -1; else printf "%d", $1/1048576 }' /sys/fs/cgroup/memory.max
    elif [ -r /sys/fs/cgroup/memory/memory.limit_in_bytes ]; then
        # cgroup v1（字节；无限制时是一个巨大值）
        awk '{ v = $1/1048576; if (v > 1048576) print -1; else printf "%d", v }' /sys/fs/cgroup/memory/memory.limit_in_bytes
    else
        echo -1
    fi
}

get_cpu_limit() {
    if [ -r /sys/fs/cgroup/cpu.max ]; then
        # cgroup v2: "quota period"，如 "20000000 100000" = 20 核；"max 100000" = 无限制
        set -- $(cat /sys/fs/cgroup/cpu.max)
        if [ "$1" != "max" ]; then
            echo $(( $1 / $2 ))
            return
        fi
    fi
    nproc 2>/dev/null || echo 2
}

MEM_LIMIT_MB="$(get_mem_limit_mb)"
[ "$MEM_LIMIT_MB" -lt 0 ] && MEM_LIMIT_MB="$(awk '/MemTotal/ {printf "%d", $2/1024}' /proc/meminfo)"

CPU_LIMIT="$(get_cpu_limit)"
[ "$CPU_LIMIT" -lt 1 ] && CPU_LIMIT=1

PER_JOB_MEM_MB=2500
MEM_JOBS=$(( MEM_LIMIT_MB * 7 / 10 / PER_JOB_MEM_MB ))
[ "$MEM_JOBS" -lt 1 ] && MEM_JOBS=1

JOBS=$(( CPU_LIMIT < MEM_JOBS ? CPU_LIMIT : MEM_JOBS ))
[ "$JOBS" -gt 4 ] && JOBS=4
JOBS="${BUILD_JOBS:-$JOBS}"

echo "==> 镜像 $IMAGE_TAG"
echo "==> 工作空间 $WORKSPACE"
echo "==> 构建类型 $BUILD_TYPE"
echo "==> 并行任务 -j${JOBS} (内存 ${MEM_LIMIT_MB}MB, CPU ${CPU_LIMIT} 核)"

# 仅在终端下分配 TTY，否则 catkin_tools 会判定非交互并关闭彩色输出；
# 非终端（CI/管道）下不加 -t，避免 docker 报错。
DOCKER_TTY=()
if [ -t 1 ]; then
    DOCKER_TTY=(-t -e "TERM=${TERM:-xterm-256color}")
fi

# 以宿主 UID 运行，避免 build/devel 在宿主机上变成 root 所有；
# HOME 指到容器内 /tmp，供 catkin_tools 写配置。
docker run --rm \
    "${DOCKER_TTY[@]+"${DOCKER_TTY[@]}"}" \
    --user "$(id -u):$(id -g)" \
    -e HOME=/tmp \
    -e USER="$(id -un)" \
    -e LOGNAME="$(id -un)" \
    -v "$WORKSPACE:/workspace/dive" \
    -w /workspace/dive \
    "$IMAGE_TAG" \
    catkin build "${PACKAGES[@]+"${PACKAGES[@]}"}" -j"$JOBS" -l"$JOBS" \
        --cmake-args -DCMAKE_BUILD_TYPE="$BUILD_TYPE"
