#!/usr/bin/env bash
set -euo pipefail
REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORKSPACE=${ISAAC_ROS_WS:-$(cd "$REPO_DIR/../.." && pwd)}
IMAGE=${ISAAC_ROS_IMAGE:-isaac-ros-pose-estimation:humble-ubuntu22.04}
CONTAINER=${ISAAC_ROS_CONTAINER:-isaac_ros_pose_humble}

case ${1:-status} in
  build)
    args=()
    if [[ -n ${BUILD_PROXY:-} ]]; then
      args+=(--build-arg "HTTP_PROXY=$BUILD_PROXY" --build-arg "HTTPS_PROXY=$BUILD_PROXY"
             --build-arg "http_proxy=$BUILD_PROXY" --build-arg "https_proxy=$BUILD_PROXY")
    fi
    docker build --network host --progress plain "${args[@]}" \
      --build-arg "UBUNTU_MIRROR=${UBUNTU_MIRROR:-https://archive.ubuntu.com/ubuntu}" \
      -f "$REPO_DIR/docker/Dockerfile.humble" -t "$IMAGE" "$REPO_DIR"
    ;;
  start)
    if docker container inspect "$CONTAINER" >/dev/null 2>&1; then
      docker start "$CONTAINER"
      exit 0
    fi
    mkdir -p "$WORKSPACE/isaac_ros_assets" "$WORKSPACE/.container-home" "$WORKSPACE/logs"
    docker run -d --name "$CONTAINER" --restart unless-stopped \
      --gpus all --network host --ipc host \
      --user "$(id -u):$(id -g "$(id -un)")" \
      -e NVIDIA_DRIVER_CAPABILITIES=compute,utility,graphics,video \
      -e HOME=/home/ubuntu -e "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-0}" \
      -e ROS_LOCALHOST_ONLY=0 \
      -v "$WORKSPACE:/workspaces/isaac_ros-dev" \
      -v "$WORKSPACE/.container-home:/home/ubuntu" "$IMAGE"
    ;;
  shell)
    flags=(-i)
    [[ ! -t 0 ]] || flags+=(-t)
    docker exec "${flags[@]}" "$CONTAINER" /usr/local/bin/isaac-humble-entrypoint bash --norc
    ;;
  test)
    docker exec "$CONTAINER" /usr/local/bin/isaac-humble-entrypoint bash -c '
      set -e
      source /etc/os-release
      test "$VERSION_ID" = 22.04
      test "$ROS_DISTRO" = humble
      isaac-gpu-smoke-test
      nvcc --version
      dpkg-query -W libnvinfer10
      for p in isaac_ros_foundationpose isaac_ros_dope isaac_ros_centerpose isaac_ros_pose_proc; do
        ros2 pkg prefix "$p"
      done
      ros2 component types
    '
    ;;
  build-engines)
    docker exec "$CONTAINER" /usr/local/bin/isaac-humble-entrypoint bash -c '
      set -euo pipefail
      model_dir=$ISAAC_ROS_WS/isaac_ros_assets/models/foundationpose
      for model in refine score; do
        max_batch=42
        [[ $model != score ]] || max_batch=252
        trtexec --onnx="$model_dir/${model}_model.onnx" \
          --saveEngine="$model_dir/${model}_trt_engine.plan" \
          --minShapes=input1:1x160x160x6,input2:1x160x160x6 \
          --optShapes=input1:1x160x160x6,input2:1x160x160x6 \
          --maxShapes=input1:${max_batch}x160x160x6,input2:${max_batch}x160x160x6 \
          --memPoolSize=workspace:2048 \
          --skipInference > "$ISAAC_ROS_WS/logs/${model}-engine.log" 2>&1
      done
      trtexec --onnx="$ISAAC_ROS_WS/isaac_ros_assets/models/synthetica_detr/sdetr_grasp.onnx" \
        --saveEngine="$ISAAC_ROS_WS/isaac_ros_assets/models/synthetica_detr/sdetr_grasp.plan" \
        --memPoolSize=workspace:2048 --skipInference > "$ISAAC_ROS_WS/logs/detector-engine.log" 2>&1
    '
    ;;
  stop) docker stop "$CONTAINER" ;;
  logs) docker logs --tail 100 "$CONTAINER" ;;
  status) docker ps -a --filter "name=^/${CONTAINER}$" ;;
  *) echo "Usage: $0 {build|start|shell|test|build-engines|stop|logs|status}" >&2; exit 2 ;;
esac
