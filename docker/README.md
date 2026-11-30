# Ubuntu 22.04 / ROS 2 Humble deployment

This branch uses Isaac ROS `release-3.2`, commit
`9caca619bcc9d637b3107e17c1a77132c9d7863b`. The fork's `main` branch is Isaac
ROS 5.1 and does not target Humble. Merely changing its operating-system image
would not provide a compatible ROS dependency stack.

The image is based on NVIDIA's Ubuntu 22.04 / Humble development image. It
installs CUDA 12.8 and TensorRT 10.9.0.34 and builds all seven packages in this
repository, including the FoundationPose CUDA extension for `sm_120` (RTX 5090).
This GPU-toolchain upgrade is a custom compatibility configuration; it is not
the unmodified NVIDIA Isaac ROS 3.2 reference image.

## Server layout

- Server: `ubuntu@192.168.200.102`
- Workspace: `/home/ubuntu/workspaces/isaac_ros_humble`
- Repository: `src/isaac_ros_pose_estimation`
- Branch: `deploy/ubuntu22.04-humble`
- Image: `isaac-ros-pose-estimation:humble-ubuntu22.04`
- Container: `isaac_ros_pose_humble`
- Container workspace: `/workspaces/isaac_ros-dev`
- Compiled ROS overlay inside the image: `/opt/isaac_ros_ws/install`

The host needs Docker, Docker Buildx, NVIDIA Container Toolkit, and a compatible
NVIDIA driver. The user running `deploy.sh` must have access to the Docker
socket. A fresh login may be needed after adding the user to the `docker` group.
The host driver is supplied to containers by NVIDIA Container Toolkit; the
Dockerfile installs the CUDA toolkit inside the image only.

## Build and use

Run on the server:

```bash
cd ~/workspaces/isaac_ros_humble/src/isaac_ros_pose_estimation
./docker/deploy.sh build
./docker/deploy.sh start
./docker/deploy.sh test
./docker/deploy.sh shell
```

The container starts as the invoking user's UID/GID, mounts the workspace, uses
host networking for ROS 2 discovery, and restarts unless explicitly stopped.
It stays ready for commands; launching a perception pipeline is a separate step.
Set `ROS_DOMAIN_ID` before `start` to select a different domain. Changing this
after the container exists requires recreating that container. `ISAAC_ROS_WS`,
`ISAAC_ROS_IMAGE`, and `ISAAC_ROS_CONTAINER` override the workspace, image, and
container defaults. Set `BUILD_PROXY` only if image-build downloads require a
proxy; it is passed as a Docker build argument and is not baked into the image.
`UBUNTU_MIRROR` can select an HTTPS Ubuntu package mirror during the build. The
server used `https://mirrors.aliyun.com/ubuntu` and its existing local proxy at
`http://127.0.0.1:7892`. The shell helper preserves the compiled overlay's
environment instead of re-sourcing the base image's interactive shell startup.

The source is copied into the image at build time. Re-run `build` after source
changes, then stop and remove the old named container and run `start` to use the
new image. The host workspace, model files, and logs survive container removal.

## FoundationPose sample

Download the pinned Humble sample and ONNX model versions on the host, then
generate GPU-specific TensorRT engines inside the container:

```bash
./docker/download_assets.sh
./docker/deploy.sh build-engines
```

Engine build logs are stored under the workspace's `logs/` directory. The build
limits TensorRT's workspace pool to 2 GiB. Engine plans are tied to this GPU and
TensorRT configuration; regenerate them after changing either.

In one container shell:

```bash
bash "$ISAAC_ROS_WS/src/isaac_ros_pose_estimation/docker/demo.sh"
```

In another container shell:

```bash
ros2 bag play -l "$ISAAC_ROS_WS/isaac_ros_assets/isaac_ros_foundationpose/quickstart.bag/"
```

This uses the supplied mustard-bottle mesh and RT-DETR detector. A live camera
setup still requires the appropriate camera driver, RGB/depth/calibration topic
mapping, and the target object's mesh and texture. The generic launch interface
is available through:

```bash
ros2 launch isaac_ros_foundationpose isaac_ros_foundationpose.launch.py --show-args
```

## Validation scope

`deploy.sh test` verifies Ubuntu/ROS versions, launches a real CUDA kernel, and
checks ROS package and component registration. These checks alone do not prove
end-to-end pose estimation. Model engine builds and the sample pipeline are
separate validation steps. Deployment results are recorded in
`DEPLOYMENT_STATUS.md` after execution.

For the real-model fixture test, fetch the supplied test images on the host:

```bash
git lfs pull upstream --include='isaac_ros_foundationpose/test/test_cases/foundationpose/**'
```

Then run inside the container shell after building the engines:

```bash
python3 "$ISAAC_ROS_WS/src/isaac_ros_pose_estimation/docker/verify_foundationpose.py"
```

This test launches FoundationPose, publishes the calibrated RGB-D/mask fixture,
and requires a finite 3D pose with a normalized quaternion. It uses ROS domain
214 with localhost discovery, cleans up its own launch process, and saves node
output to `logs/foundationpose-fixture.log`. It verifies inference, not pose
accuracy against a ground-truth benchmark.

Add `--demo` to verify the full RT-DETR and FoundationPose pipeline with frames
from the quickstart bag. This mode publishes at 1 Hz and disables input frame
dropping. Its node log is `logs/foundationpose-demo.log`.
