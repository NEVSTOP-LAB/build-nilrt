# 构建 NI Linux Real-Time x64 库

本仓库提供两个 GitHub Actions 入口。`setup` 提供通用的 C/C++ 构建工具链；根 Action 保留 CSM MassData 的专用构建和打包流程。二者都使用 Ubuntu 的 GCC 和 NI 2017 SDK 的 x64 目标 sysroot，在解包前校验下载文件的固定 SHA-256。SDK 不随仓库分发。

## 通用 C/C++ 入口：`setup`

使用 Ubuntu 24.04 x64 runner，需有 `gcc`、`g++`、`curl`、GNU `tar`、`bzip2` 和 `sha256sum`。下面的构建示例还使用 CMake 和 Ninja。请把 `<commit-sha>` 替换为已包含 `setup` 的完整提交 SHA；`v1` 和 `v1.0.0` 不包含 `setup`。

```yaml
jobs:
  build:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@v4
      - uses: NEVSTOP-LAB/build-nilrt/setup@<commit-sha>
        id: nilrt
      - name: 构建并安装项目库
        shell: bash
        env:
          NILRT_TOOLCHAIN: ${{ steps.nilrt.outputs.toolchain-file }}
        run: |
          cmake -S . -B build/nilrt -G Ninja \
            -DCMAKE_TOOLCHAIN_FILE="$NILRT_TOOLCHAIN" -DCMAKE_BUILD_TYPE=Release
          cmake --build build/nilrt --parallel
          cmake --install build/nilrt --prefix "$PWD/stage/nilrt"
```

| 输出 | 含义 |
|---|---|
| `sysroot` | 已校验并解包的 NI 2017 SDK x64 目标 sysroot 绝对路径 |
| `toolchain-file` | 传给 `CMAKE_TOOLCHAIN_FILE` 的绝对路径 |

`setup` 没有项目级输入，不构建或发布任何产物。两个路径在同一个 job 内有效；初次配置时应使用新的构建目录，不要复用宿主机的 CMake 缓存。调用方自行指定构建目标、依赖、安装路径、产物检查和上传步骤。如果项目使用 `pkg-config`，也需自行将它指向目标依赖，而不是 Ubuntu 的 `.pc` 文件。

### ABI 和验证范围

- glibc 目标基线是 **2.17**。工具链优先使用目标启动对象，并限制 CMake 在目标 sysroot 中查找库、头文件和包；宿主机程序仍在宿主机上查找。发布前应检查每个产物及其依赖的 ELF 架构、动态依赖和最高 `GLIBC_*` 需求。
- C++ 使用宿主机 G++，链接优先选用 SDK 的 `libstdc++.so.6` 和 `libgcc_s.so.1`，**不是**把 Ubuntu 的运行库视为旧目标可用。工具链默认设置 `_GLIBCXX_USE_CXX11_ABI=0`，因为 SDK 运行库没有新版 `std::string` ABI；这不限制 C++ 语言标准。跨库传递 C++ 类型时，相关对象必须使用相同 ABI。宿主机头文件提供的 API 不一定能在旧运行库上链接或运行。应检查产物的 `GLIBCXX_*`、`CXXABI_*` 等需求；不需要保留未解析符号的共享库可用 `-Wl,-z,defs` 提前发现链接错误。不要用宿主机 `ldd` 的成功代替目标验证。
- 本仓库 CI 用 `std::string` 和 C++ 异常实际构建并运行探针，记录所需的 `GLIBCXX_*`、`CXXABI_*` 以及 SDK 各自提供的最高版本；在 glibc 2.17 容器里验证实际加载的是 SDK 的 C++ 运行库。CI 还固定提交检出 CSM MassData 和 CSM C-Arguments，用本次构建的目标 MassData 库链接 C-Arguments，并在同基线容器验证加载。容器检查不等同于 NI Linux Real-Time：发布前仍须在支持的真机镜像上验证加载、运行时版本和实际行为。

在 Ubuntu 24.04 的 CI 中，C 和 C++ 探针的最高 glibc 符号需求分别为 `GLIBC_2.17` 和 `GLIBC_2.14`。该 C++ 探针需要 `GLIBCXX_3.4`、`GLIBCXX_3.4.20` 和 `CXXABI_1.3`；SDK 提供的最高版本分别是 `GLIBCXX_3.4.20` 和 `CXXABI_1.3.8`。这些是探针的实测结果，不是其他 C++ 项目的兼容性保证。

## 兼容入口：根 Action

根 Action 仍专用于 [CSM MassData](https://github.com/NEVSTOP-LAB/CSM-MassData-Parameter-Support)，需要其 CMake 安装布局和 C ABI。在 Ubuntu 24.04 x64 runner 上先检出 MassData 源码，再调用：

```yaml
- uses: NEVSTOP-LAB/build-nilrt@v1
  with:
    source-directory: core
```

`source-directory` 相对于调用方工作区，默认为 `core`。根 Action 还需要 CMake、Ninja、binutils 和 Docker，并生成 `package/nilinuxrt64/` 下的两个共享库文件名和 `package/include/` 下的公开头文件；不会上传文件或推送到 Git。若需要不可变引用，使用对应发布提交的完整 SHA。
