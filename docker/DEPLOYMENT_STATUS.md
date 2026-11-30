# Deployment status — 2026-11-19

Deployment completed on 2026-11-19 (Asia/Shanghai). The container is running and
both real-model inference checks passed.

- Target: `ubuntu@192.168.200.102`, hostname `michael`, x86_64.
- Host: Ubuntu 22.04.5, RTX 5090 (32 GB), NVIDIA driver 595.80.
- Installed Docker 29.1.3, Docker Buildx, Git LFS, and NVIDIA Container Toolkit
  1.20.2; enabled Docker and configured the NVIDIA runtime.
- Added `ubuntu` to the Docker group. Existing login sessions need a fresh login
  or `sg docker`; the deployment build uses the latter.
- Workspace: `/home/ubuntu/workspaces/isaac_ros_humble`.
- Source baseline: Isaac ROS release-3.2,
  `9caca619bcc9d637b3107e17c1a77132c9d7863b`.
- Deployment branch: `deploy/ubuntu22.04-humble`; `origin/main` remains available.
- Downloaded FoundationPose assets 3.2.0, refine/score ONNX 1.0.0, and Synthetica
  DETR ONNX 1.0.0, plus the supplied FoundationPose test images.
- Docker build log: `logs/docker-build.log` in the server workspace.
- Image: `isaac-ros-pose-estimation:humble-ubuntu22.04`.
- Image digest: `sha256:48d79537fe8877303229812bc8bc3fc199288ca8b257c771aa3fc9da87ebec0f`.
- Container: `isaac_ros_pose_humble`, running as UID/GID `1000:1000`, with
  `unless-stopped` restart policy, host networking, and GPU access.
- Container OS: Ubuntu 22.04.4 LTS; ROS distribution: Humble.
- Container toolchain: CUDA 12.8.2 (`nvcc` 12.8.93), TensorRT 10.9.0.34.

## Verified

- All seven repository packages compiled successfully from the Humble source.
- FoundationPose CUDA extension contains native `sm_120` binaries for RTX 5090.
- A real CUDA kernel returned the expected result, 42, on the RTX 5090.
- The four ROS node packages resolve to `/opt/isaac_ros_ws/install`; their
  components are registered.
- Refine, score, and Synthetica DETR engines built and deserialized successfully.
- FoundationPose with the supplied RGB-D/mask fixture produced position
  `[-0.4338974, 0.1331707, 0.7976956]` metres and a finite normalized quaternion.
- The full RT-DETR → mask → FoundationPose pipeline, using frames from the
  supplied quickstart bag, produced position
  `[-0.4350625, 0.1339297, 0.7972473]` metres and a finite normalized quaternion.
- Both inference tests used ROS domain 214 with localhost discovery. The demo
  test disabled frame dropping for its 1 Hz sample publisher.
- Docker is enabled at host startup. Validation processes were stopped; the
  persistent container remains ready for use.

Evidence is in the server workspace's `logs/` directory:

- `docker-build.log`
- `runtime-smoke.log`
- `refine-engine.log`, `score-engine.log`, `detector-engine.log`
- `foundationpose-verification.log`, `foundationpose-fixture.log`
- `demo-verification.log`, `foundationpose-demo.log`
- `model-checksums.sha256`

## Usage

```bash
ssh ubuntu@192.168.200.102
cd ~/workspaces/isaac_ros_humble/src/isaac_ros_pose_estimation
./docker/deploy.sh shell
```

The perception pipeline starts on demand with `docker/demo.sh` inside the
container; the persistent container itself runs `sleep infinity`. Follow
`docker/README.md` to replay the sample or use the generic FoundationPose launch
with live inputs. A live camera, object mesh/texture, calibration, and topic
mapping have not been configured.

## Limits and observations

This validates pose production, not pose accuracy against ground truth. DOPE and
CenterPose were built and registered but were not tested with their own models.
The complete demo logged an `rclcpp::exceptions::RCLError` during SIGINT cleanup,
after producing the successful pose. This shutdown behavior is not resolved;
the container remained running and no demo process was left behind.

This custom Humble/CUDA 12.8 configuration is not NVIDIA's unmodified 3.2
reference image. The build used `BUILD_PROXY=http://127.0.0.1:7892` and
`UBUNTU_MIRROR=https://mirrors.aliyun.com/ubuntu` for the server's network. Proxy
settings are build arguments, not runtime environment settings. Approximately
124 GiB of host disk space remained after installation, including build caches.

The NVIDIA driver and existing robot/application processes have not been
reconfigured. No repository changes have been pushed to GitHub.
