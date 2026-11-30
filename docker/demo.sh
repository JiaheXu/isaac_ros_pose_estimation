#!/usr/bin/env bash
set -euo pipefail
: "${ISAAC_ROS_WS:=/workspaces/isaac_ros-dev}"
ASSETS=$ISAAC_ROS_WS/isaac_ros_assets
exec ros2 launch isaac_ros_examples isaac_ros_examples.launch.py \
  launch_fragments:=foundationpose \
  "interface_specs_file:=$ASSETS/isaac_ros_foundationpose/quickstart_interface_specs.json" \
  "mesh_file_path:=$ASSETS/isaac_ros_foundationpose/Mustard/textured_simple.obj" \
  "texture_path:=$ASSETS/isaac_ros_foundationpose/Mustard/texture_map.png" \
  "score_engine_file_path:=$ASSETS/models/foundationpose/score_trt_engine.plan" \
  "refine_engine_file_path:=$ASSETS/models/foundationpose/refine_trt_engine.plan" \
  "rt_detr_engine_file_path:=$ASSETS/models/synthetica_detr/sdetr_grasp.plan" "$@"
