FROM ubuntu:20.04
LABEL maintainer="iinnoovo123@gmail.com"

ENV DEBIAN_FRONTEND=noninteractive
ARG HTTP_PROXY HTTPS_PROXY http_proxy https_proxy NO_PROXY no_proxy
ARG UBUNTU_MIRROR=mirrors.tuna.tsinghua.edu.cn
ARG ROS_MIRROR=mirrors.tuna.tsinghua.edu.cn/ros

# =====================================
# 1. 替换 Ubuntu 软件源
# =====================================
RUN sed -i \
    -e "s|http://archive.ubuntu.com/ubuntu|http://${UBUNTU_MIRROR}/ubuntu|g" \
    -e "s|http://security.ubuntu.com/ubuntu|http://${UBUNTU_MIRROR}/ubuntu|g" \
    /etc/apt/sources.list

# =======================================================
# 2. 基础工具 + ROS 软件源
# =======================================================
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      gnupg \
      lsb-release \
 && curl -fsSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key \
      -o /usr/share/keyrings/ros-archive-keyring.gpg \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] https://${ROS_MIRROR}/ubuntu $(lsb_release -sc) main" \
      > /etc/apt/sources.list.d/ros1-latest.list \
 && rm -rf /var/lib/apt/lists/*

# =======================================================
# 3. DIVE 系统依赖 + ROS Noetic
# =======================================================
RUN apt-get update && apt-get install -y --no-install-recommends \
      build-essential \
      cmake \
      git \
      wget \
      unzip \
      pkg-config \
      libeigen3-dev \
      libpcl-dev \
      libarmadillo-dev \
      libopencv-dev \
      libboost-system-dev \
      libboost-filesystem-dev \
      qtbase5-dev \
      libqt5opengl5-dev \
      ros-noetic-ros-base \
      ros-noetic-tf \
      ros-noetic-rviz \
      ros-noetic-pcl-ros \
      ros-noetic-pcl-conversions \
      ros-noetic-cv-bridge \
      ros-noetic-image-transport \
      ros-noetic-laser-geometry \
      ros-noetic-dynamic-reconfigure \
      ros-noetic-nodelet \
      ros-noetic-cmake-modules \
      ros-noetic-message-generation \
      ros-noetic-message-runtime \
      python3-catkin-tools \
      python3-rosdep \
 && rm -rf /var/lib/apt/lists/*

# =======================================================
# 4. NLopt 与 backward.hpp 依赖
#    bspline_opt 硬编码使用 /usr/local 下的 NLopt；
#    backward.hpp 默认 BACKWARD_HAS_DW=1，需要 libdw-dev
# =======================================================
ARG NLOPT_VERSION=2.7.1
RUN apt-get update && apt-get install -y --no-install-recommends \
      libdw-dev \
 && rm -rf /var/lib/apt/lists/* \
 && wget -q -T 30 -t 3 \
      -O /tmp/nlopt.tar.gz "https://github.com/stevengj/nlopt/archive/refs/tags/v${NLOPT_VERSION}.tar.gz" \
 && tar -xzf /tmp/nlopt.tar.gz -C /tmp \
 && cmake -S "/tmp/nlopt-${NLOPT_VERSION}" -B "/tmp/nlopt-${NLOPT_VERSION}/build" \
      -DCMAKE_BUILD_TYPE=Release \
      -DNLOPT_CXX=ON \
      -DNLOPT_PYTHON=OFF \
      -DNLOPT_OCTAVE=OFF \
      -DNLOPT_MATLAB=OFF \
      -DNLOPT_GUILE=OFF \
      -DNLOPT_FORTRAN=OFF \
      -DNLOPT_SWIG=OFF \
 && cmake --build "/tmp/nlopt-${NLOPT_VERSION}/build" -j"$(nproc)" \
 && cmake --install "/tmp/nlopt-${NLOPT_VERSION}/build" \
 && ldconfig \
 && rm -rf /tmp/*

# =======================================================
# 5. 运行环境
# =======================================================
RUN ln -sf /usr/include/eigen3/Eigen /usr/include/Eigen

ENV ROS_DISTRO=noetic
ENV DISABLE_ROS1_EOL_WARNINGS=1
ENV CATKIN_WS=/workspace/dive

RUN rosdep init && rosdep update

RUN mkdir -p "${CATKIN_WS}/src" \
 && printf '%s\n' \
      'source /opt/ros/noetic/setup.bash' \
      '[ -f /workspace/dive/devel/setup.bash ] && source /workspace/dive/devel/setup.bash' \
      >> /root/.bashrc
      
RUN printf '%s\n' \
      '#!/bin/bash' \
      'set -e' \
      'source /opt/ros/noetic/setup.bash' \
      '[ -f /workspace/dive/devel/setup.bash ] && source /workspace/dive/devel/setup.bash' \
      'exec "$@"' \
      > /ros_entrypoint.sh \
 && chmod +x /ros_entrypoint.sh

WORKDIR ${CATKIN_WS}

ENTRYPOINT ["/ros_entrypoint.sh"]
CMD ["/bin/bash"]
