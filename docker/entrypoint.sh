#!/usr/bin/env bash
set -e
source /opt/ros/humble/setup.bash
source /opt/isaac_ros_ws/install/setup.bash
exec "$@"
