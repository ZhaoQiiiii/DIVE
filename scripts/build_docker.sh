#!/usr/bin/env bash
# build_docker.sh — 构建 DIVE 开发环境镜像
#
# 用法:
#   ./scripts/build_docker.sh              # 自动选择代理
#   ./scripts/build_docker.sh --no-proxy   # 强制无代理构建
#   IMAGE_TAG=dive:test ./scripts/build_docker.sh
#
# 代理优先级：HTTP_PROXY → http_proxy → http://127.0.0.1:7890

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${REPO_ROOT:-$(realpath "$SCRIPT_DIR/..")}"
IMAGE_TAG="${IMAGE_TAG:-dive:noetic}"
DOCKERFILE="$REPO_ROOT/docker/Dockerfile"

usage() {
    sed -n '/^# 用法:/,/^$/p' "$0" | sed 's/^# \{0,1\}//'
}

no_proxy_mode=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help)  usage; exit 0 ;;
        --no-proxy) no_proxy_mode=1; shift ;;
        *)
            echo "错误: 未知参数 $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

[ -s "$DOCKERFILE" ] || { echo "错误: 找不到或为空 $DOCKERFILE" >&2; exit 1; }
command -v docker >/dev/null 2>&1 || { echo "错误: 没有可用的 docker" >&2; exit 1; }

# 优先级：HTTP_PROXY → http_proxy → 127.0.0.1:7890；--no-proxy 强制关闭。
# 代理不可达时：显式配置（任一 proxy 变量已设置）直接报错；仅内置默认值则自动降级。
proxy_from_env=0
if [ -n "${HTTP_PROXY+x}${http_proxy+x}${HTTPS_PROXY+x}${https_proxy+x}" ]; then
    proxy_from_env=1
fi
http_proxy_arg="${HTTP_PROXY-${http_proxy-http://127.0.0.1:7890}}"
https_proxy_arg="${HTTPS_PROXY-${https_proxy-http://127.0.0.1:7890}}"
if [ "$no_proxy_mode" -eq 1 ]; then
    http_proxy_arg=""
    https_proxy_arg=""
fi

if [ -n "$http_proxy_arg" ]; then
    proxy_hostport="${http_proxy_arg#*://}"
    proxy_hostport="${proxy_hostport%%/*}"
    if ! timeout 3 bash -c "exec 3<>/dev/tcp/${proxy_hostport%:*}/${proxy_hostport##*:}" 2>/dev/null; then
        if [ "$proxy_from_env" -eq 1 ]; then
            echo "错误: 代理 $http_proxy_arg 连不上；修正代理环境变量，或加 --no-proxy 重新执行" >&2
            exit 1
        fi
        echo "警告: 默认代理 $http_proxy_arg 不可达，本次改为无代理构建" >&2
        http_proxy_arg=""
        https_proxy_arg=""
    fi
fi

build_args=()
[ -n "$http_proxy_arg" ] && build_args+=(
    --build-arg "http_proxy=$http_proxy_arg"
    --build-arg "HTTP_PROXY=$http_proxy_arg"
)
[ -n "$https_proxy_arg" ] && build_args+=(
    --build-arg "https_proxy=$https_proxy_arg"
    --build-arg "HTTPS_PROXY=$https_proxy_arg"
)

echo "==> 镜像 $IMAGE_TAG"
echo "==> Dockerfile $DOCKERFILE"
echo "==> 上下文 $REPO_ROOT"
echo "==> 代理 ${http_proxy_arg:-（不使用）}"

docker build \
    --network host \
    "${build_args[@]+"${build_args[@]}"}" \
    -t "$IMAGE_TAG" \
    -f "$DOCKERFILE" \
    "$REPO_ROOT"
