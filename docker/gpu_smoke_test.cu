#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>

static void check(cudaError_t status) {
  if (status != cudaSuccess) {
    std::fprintf(stderr, "CUDA error: %s\n", cudaGetErrorString(status));
    std::exit(1);
  }
}

__global__ void add(int* value) { *value += 7; }

int main() {
  cudaDeviceProp device{};
  check(cudaGetDeviceProperties(&device, 0));
  int value = 35;
  int* gpu_value = nullptr;
  check(cudaMalloc(&gpu_value, sizeof(value)));
  check(cudaMemcpy(gpu_value, &value, sizeof(value), cudaMemcpyHostToDevice));
  add<<<1, 1>>>(gpu_value);
  check(cudaGetLastError());
  check(cudaDeviceSynchronize());
  check(cudaMemcpy(&value, gpu_value, sizeof(value), cudaMemcpyDeviceToHost));
  check(cudaFree(gpu_value));
  std::printf("GPU: %s; compute capability %d.%d; CUDA kernel result: %d\n",
              device.name, device.major, device.minor, value);
  return value == 42 ? 0 : 1;
}
