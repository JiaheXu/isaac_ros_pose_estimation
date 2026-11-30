#!/usr/bin/env bash
set -euo pipefail
REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORKSPACE=${ISAAC_ROS_WS:-$(cd "$REPO_DIR/../.." && pwd)}
ASSETS=$WORKSPACE/isaac_ros_assets
mkdir -p "$ASSETS/models/foundationpose" "$ASSETS/models/synthetica_detr"

download() {
  local url=$1 destination=$2
  if [[ ! -s $destination ]]; then
    curl -fL --retry 3 --connect-timeout 15 "$url" -o "$destination.partial"
    mv "$destination.partial" "$destination"
  fi
}

download https://api.ngc.nvidia.com/v2/resources/nvidia/isaac/isaac_ros_foundationpose_assets/versions/3.2.0/files/quickstart.tar.gz \
  "$ASSETS/quickstart.tar.gz"
tar -xzf "$ASSETS/quickstart.tar.gz" -C "$ASSETS"
for model in refine score; do
  download "https://api.ngc.nvidia.com/v2/models/nvidia/isaac/foundationpose/versions/1.0.0_onnx/files/${model}_model.onnx" \
    "$ASSETS/models/foundationpose/${model}_model.onnx"
done
download https://api.ngc.nvidia.com/v2/models/nvidia/isaac/synthetica_detr/versions/1.0.0_onnx/files/sdetr_grasp.onnx \
  "$ASSETS/models/synthetica_detr/sdetr_grasp.onnx"
