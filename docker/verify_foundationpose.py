#!/usr/bin/env python3
"""Run real FoundationPose inference on NVIDIA's supplied RGB-D/mask fixture."""
import argparse
import json
import math
import os
from pathlib import Path
import signal
import sqlite3
import subprocess
import time

import cv2
from cv_bridge import CvBridge
import numpy as np
import rclpy
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message
from sensor_msgs.msg import CameraInfo, Image
from vision_msgs.msg import Detection3DArray


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--demo", action="store_true", help="Include RT-DETR and the quickstart bag")
    options = parser.parse_args()
    # Keep this validation separate from ROS nodes operating the robot.
    os.environ["ROS_DOMAIN_ID"] = "214"
    os.environ["ROS_LOCALHOST_ONLY"] = "1"
    workspace = Path(os.environ.get("ISAAC_ROS_WS", "/workspaces/isaac_ros-dev"))
    fixture = workspace / "src/isaac_ros_pose_estimation/isaac_ros_foundationpose/test/test_cases/foundationpose"
    models = workspace / "isaac_ros_assets/models/foundationpose"
    sample = workspace / "isaac_ros_assets/isaac_ros_foundationpose/Mustard"
    log_path = workspace / ("logs/foundationpose-demo.log" if options.demo else "logs/foundationpose-fixture.log")
    bridge = CvBridge()
    color = cv2.imread(str(fixture / "mustard_rgb.png"))
    depth = cv2.imread(str(fixture / "mustard_depth.png"), cv2.IMREAD_UNCHANGED)
    mask = cv2.imread(str(fixture / "mustard_mask.png"), cv2.IMREAD_GRAYSCALE)
    if any(value is None for value in (color, depth, mask)):
        raise RuntimeError("Missing fixture images; fetch the FoundationPose test fixtures with Git LFS")
    messages = [
        bridge.cv2_to_imgmsg(cv2.cvtColor(color, cv2.COLOR_BGR2RGB), "rgb8"),
        bridge.cv2_to_imgmsg(depth.astype(np.float32) / 1000.0, "32FC1"),
        bridge.cv2_to_imgmsg(mask, "mono8"),
    ]
    calibration = json.loads((fixture / "camera_info.json").read_text())
    info = CameraInfo()
    info.width = calibration["width"]
    info.height = calibration["height"]
    info.distortion_model = calibration["distortion_model"]
    for key in ("D", "K", "R", "P"):
        setattr(info, key.lower(), [float(x) for x in calibration[key]])
    messages.append(info)
    topics = ["/rgb/image_rect_color", "/depth_registered/image_rect", "/segmentation", "/rgb/camera_info"]
    if options.demo:
        bag = workspace / "isaac_ros_assets/isaac_ros_foundationpose/quickstart.bag/quickstart.bag_0.db3"
        with sqlite3.connect(f"file:{bag}?mode=ro", uri=True) as connection:
            rows = connection.execute(
                "SELECT topics.name, topics.type, messages.data "
                "FROM messages JOIN topics ON messages.topic_id=topics.id ORDER BY messages.timestamp"
            ).fetchall()
        topics = ["/" + name.lstrip("/") for name, _, _ in rows]
        messages = [deserialize_message(data, get_message(message_type)) for _, message_type, data in rows]
    rclpy.init()
    node = rclpy.create_node("foundationpose_deployment_validation")
    publishers = [
        node.create_publisher(type(message), topic, 10)
        for message, topic in zip(messages, topics)
    ]
    received = []
    node.create_subscription(Detection3DArray, "/output", received.append, 10)
    arguments = [
        "ros2", "launch", "isaac_ros_foundationpose", "isaac_ros_foundationpose.launch.py",
        f"mesh_file_path:={sample / 'textured_simple.obj'}",
        f"texture_path:={sample / 'texture_map.png'}",
        f"refine_engine_file_path:={models / 'refine_trt_engine.plan'}",
        f"score_engine_file_path:={models / 'score_trt_engine.plan'}",
    ]
    if options.demo:
        arguments = [
            "bash", str(workspace / "src/isaac_ros_pose_estimation/docker/demo.sh"),
            "input_images_drop_freq:=0",
        ]
    with log_path.open("w") as log:
        process = subprocess.Popen(arguments, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            deadline = time.monotonic() + 180
            next_publish = 0.0
            while time.monotonic() < deadline and not received:
                if process.poll() is not None:
                    raise RuntimeError(f"FoundationPose exited with {process.returncode}; inspect {log_path}")
                if time.monotonic() >= next_publish:
                    stamp = node.get_clock().now().to_msg()
                    for publisher, message in zip(publishers, messages):
                        message.header.stamp = stamp
                        message.header.frame_id = "tf_camera"
                        publisher.publish(message)
                    next_publish = time.monotonic() + 1.0
                rclpy.spin_once(node, timeout_sec=0.1)
            if not received or not received[0].detections:
                raise RuntimeError(f"No pose received within 180 seconds; inspect {log_path}")
            detection = received[0].detections[0]
            pose = detection.results[0].pose.pose if detection.results else detection.bbox.center
            position = [pose.position.x, pose.position.y, pose.position.z]
            quaternion = [pose.orientation.x, pose.orientation.y, pose.orientation.z, pose.orientation.w]
            if not all(math.isfinite(x) for x in position + quaternion):
                raise RuntimeError("Pose contains non-finite values")
            if not (0 < position[2] < 10 and abs(sum(x*x for x in quaternion) - 1) < 0.05):
                raise RuntimeError(f"Invalid fixture pose: {position}, {quaternion}")
            print(json.dumps({"result": "PASS", "position_m": position, "quaternion_xyzw": quaternion}))
        finally:
            if process.poll() is None:
                os.killpg(process.pid, signal.SIGINT)
                try:
                    process.wait(timeout=20)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
                    process.wait()
            node.destroy_node()
            rclpy.shutdown()


if __name__ == "__main__":
    main()
