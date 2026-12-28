# 构建 NI Linux Real-Time x64 库

为在 Ubuntu 上构建 NI Linux Real-Time（NILRT）x64 共享库的 C/C++ 项目提供两个独立的 GitHub Actions：

| Action | 用途 |
|---|---|
| `NEVSTOP-LAB/build-nilrt/setup@v2` | 准备已校验的 NI 2017 SDK 目标 sysroot 和 CMake 工具链。不替项目构建、打包或发布。 |
| `NEVSTOP-LAB/build-nilrt/verify@v2` | 检查共享库的 ELF 架构和 ABI 版本。不需要 SDK，可以单独使用。 |

## 快速开始

**正式接入推荐使用 `setup@v2` 和 `verify@v2`（小写 `v2`）**，随 v2 系列接收兼容更新。只有需要锁定具体版本时才用版本标签（例如 `@v2.1.0`）；需要不可变引用或组织策略要求时才用完整提交 SHA。Actions 日志里的 SHA 是本次运行解析到的提交，不需要抄回 workflow 的 `uses:`。

下面的工作流在 Ubuntu 24.04 x64 上构建、安装并检查共享库。将 `cmake -S .` 指向项目的 `CMakeLists.txt` 所在目录，并把 `libraries` 中的示例路径换成实际安装的共享库。

```yaml
name: 构建 NILRT 库
on: workflow_dispatch

permissions:
  contents: read

jobs:
  build:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v4
      - uses: NEVSTOP-LAB/build-nilrt/setup@v2
        id: nilrt
      - name: 构建并安装
        shell: bash
        env:
          NILRT_TOOLCHAIN: ${{ steps.nilrt.outputs.toolchain-file }}
        run: |
          cmake -S . -B build/nilrt -G Ninja \
            -DCMAKE_TOOLCHAIN_FILE="$NILRT_TOOLCHAIN" \
            -DCMAKE_BUILD_TYPE=Release
          cmake --build build/nilrt --parallel
          cmake --install build/nilrt --prefix "$PWD/stage/nilrt"
      - uses: NEVSTOP-LAB/build-nilrt/verify@v2
        with:
          libraries: |
            stage/nilrt/lib/libexample.so
```

维护者先验证具体版本，再将 `v2` 标签移到通过验证的提交。不兼容变更使用新的主版本标签。

## `setup`：准备工具链

### 输入

| 输入 | 必填 | 默认值 | 说明 |
|---|---|---|---|
| `sdk-archive` | 否 | `NILRT_SDK_ARCHIVE`；未设置则从 NI 下载 | 调用方已准备好的原始 `.tar.bz2`，支持绝对路径或相对于工作区的路径。非空时优先于 runner 环境变量。 |

### 输出

| 输出 | 说明 |
|---|---|
| `sdk-id` | SDK 配置标识：`nilrt-2017-x64`。 |
| `sysroot` | 目标 sysroot 的绝对路径。 |
| `toolchain-file` | CMake 工具链文件的绝对路径，传给 `CMAKE_TOOLCHAIN_FILE`。 |
| `pkg-config` | 只查找目标 `.pc` 文件的 `pkg-config` 包装脚本绝对路径。 |

输出的路径只在当前 job 内有效。首次配置时请使用新的构建目录，不要复用宿主机的 CMake 缓存。

### SDK 下载与复用

`setup` 优先使用非空的 `sdk-archive` 输入，其次使用 runner 环境变量 `NILRT_SDK_ARCHIVE`。两者都没提供路径时，才从 NI 下载 [`oecore-i686-core2-64-toolchain-5.0.tar.bz2`](https://download.ni.com/support/softlib/labview/labview_rt/2017/Linux%20Toolchains/win32/oecore-i686-core2-64-toolchain-5.0.tar.bz2)。[CI 日志](https://github.com/NEVSTOP-LAB/build-nilrt/actions/runs/51551949593/job/159325899631) 显示整包约 **247 MiB**；这是压缩包大小，不是 sysroot 解压后的大小。

Action 校验归档的固定 SHA-256，只解压 `sysroots/core2-64-nilrt-linux/`，其中包含目标头文件、链接启动对象、glibc 和 C++ 运行库等。编译使用 Ubuntu 的 GCC/G++，不运行归档里的 Windows 工具。本公开仓库及其 Release 不分发 SDK。

要在受信任的自托管 runner 上复用预置 SDK，把原始归档放在 runner 用户可读的固定位置，并在 runner 进程的环境中设置 `NILRT_SDK_ARCHIVE` 为文件的绝对路径。这样使用该 runner 的工作流不必逐仓传入 `sdk-archive`。只创建 GitHub Actions 的仓库变量（`vars`）不会自动设置 shell 环境变量；若路径由工作流管理，可通过 `env` 或 `sdk-archive` 传给 Action。

如果前序步骤已从缓存恢复原始归档，可以显式传入路径：

```yaml
- uses: NEVSTOP-LAB/build-nilrt/setup@v2
  id: nilrt
  with:
    sdk-archive: .cache/nilrt/oecore-i686-core2-64-toolchain-5.0.tar.bz2
```

本地归档和默认下载使用同一校验值。选定本地路径后，文件不可读或校验失败会直接报错，不会尝试其他来源。Action 不写入或删除预置或调用方提供的归档。

#### 组织内部私有镜像

确认 SDK 许可允许组织内部再分发后，维护者可将未经修改的原始归档作为独立私库的 Release 附件。镜像仅供获授权的组织内部构建使用，禁止转发或另行分发。公开 Action 不检测组织成员身份，也不访问私库；未配置镜像或本地路径的调用方保留原来的 `setup` 步骤，从 NI 下载。

获授权的内部工作流可用下面的步骤替换原来的 `setup` 步骤。将 `NILRT_SDK_MIRROR_REPO` 设为镜像仓库的 `owner/repo`，`NILRT_SDK_MIRROR_TAG` 设为已发布的固定版本标签，不使用 `latest`。示例从调用方的 Actions secret 读取凭据；凭据只需镜像私库的 `Contents: read` 权限，调用仓库默认的 `GITHUB_TOKEN` 无法读取另一个私库。只在受信任的工作流中使用该凭据。

```yaml
- name: 从私有镜像下载 NILRT SDK
  shell: bash
  env:
    GH_TOKEN: ${{ secrets.NILRT_SDK_MIRROR_TOKEN }}
    MIRROR_REPO: ${{ vars.NILRT_SDK_MIRROR_REPO }}
    MIRROR_TAG: ${{ vars.NILRT_SDK_MIRROR_TAG }}
  run: |
    gh release download "${MIRROR_TAG:?Set NILRT_SDK_MIRROR_TAG}" \
      --repo "${MIRROR_REPO:?Set NILRT_SDK_MIRROR_REPO}" \
      --pattern 'oecore-i686-core2-64-toolchain-5.0.tar.bz2' \
      --output "$RUNNER_TEMP/nilrt-2017-sdk.tar.bz2"
- uses: NEVSTOP-LAB/build-nilrt/setup@v2
  id: nilrt
  with:
    sdk-archive: ${{ runner.temp }}/nilrt-2017-sdk.tar.bz2
```

镜像下载或校验失败时，工作流会报错，不会自动切换来源。若发现授权、完整性或兼容性问题，维护者应立即停止分发并撤下附件；内部调用方移除镜像下载步骤和指向镜像的本地路径配置，即可恢复到其他已配置的本地来源或 NI 官方源。

### 目标依赖查找

CMake 在目标 sysroot 中查找库、头文件和包，构建用的程序仍从宿主机查找。`FindPkgConfig` 默认使用目标包装脚本；脚本忽略宿主机的 `PKG_CONFIG_PATH`，只查询 sysroot 下的 `usr/lib/pkgconfig`、`usr/share/pkgconfig` 和 `lib/pkgconfig`。非 CMake 构建可直接调用 `pkg-config` 输出所指的脚本。

若项目需要额外依赖，先把目标库、头文件和 `.pc` 文件按目标目录布局安装到 sysroot，或显式提供自己的 `PKG_CONFIG_EXECUTABLE`。直接调用宿主机的 `pkg-config` 不受工具链限制。

## `verify`：独立检查共享库

如果已有构建产物，可以只运行 `verify`。它不依赖 `setup`，也不下载 SDK。

| 输入 | 必填 | 说明 |
|---|---|---|
| `libraries` | 是 | 每行一个共享库路径，支持绝对路径或相对于工作区的路径。将需要随产物一起发布的依赖库逐一列入。 |

`verify` 没有步骤输出。它检查输入文件是否为 ELF64 x86-64 共享库，以及直接引用的版本是否超过 `GLIBC_2.17`、`GLIBCXX_3.4.20` 或 `CXXABI_1.3.8`。失败时在日志中指出问题并让步骤失败。不递归检查依赖、不加载产物，也不保证设备提供每个符号。

也可检出本仓库，在 Linux 上执行 `bash verify/check.sh <库路径>...`。

## 运行要求与限制

- **`setup`**：使用 Ubuntu 24.04 x64 runner，需有 `gcc`、`g++`、GNU `tar`、`bzip2` 和 `sha256sum`；默认下载还需要 `curl`。快速开始示例使用 CMake 和 Ninja；只有查询 `.pc` 文件时才需要 `pkg-config`。
- **`verify`**：Linux runner 上需有 `binutils`（`readelf`），不需要 CMake 或 Docker。
- **C++ ABI**：工具链优先链接 SDK 的 `libstdc++.so.6` 和 `libgcc_s.so.1`，默认设置 `_GLIBCXX_USE_CXX11_ABI=0`，因为 SDK 运行库不提供新版 `std::string` ABI。这不限制 C++ 语言标准；跨库传递 C++ 类型时，相关对象须使用相同 ABI。宿主机头文件提供的 API 不一定能在旧运行库上链接或运行。若共享库不需要保留未解析符号，可使用 `-Wl,-z,defs` 提前发现链接错误。

## 验证

[本仓库 CI](https://github.com/NEVSTOP-LAB/build-nilrt/actions/workflows/smoke.yml) 验证目标 `.pc` 文件不会被宿主机路径覆盖，构建 C/C++ 探针，并用同一套 NILRT 工具链构建和链接两个有依赖关系的共享库。在 glibc 2.17 容器中，CI 验证共享库及其依赖能加载，并确认使用 `std::string` 和异常的 C++ 探针实际加载的是 SDK 的 C++ 运行库。下游测试样本不是使用 `setup` 或 `verify` 的前置条件。

| 实测项目 | 结果 |
|---|---|
| C 探针最高 glibc 需求 | `GLIBC_2.17` |
| C++ 探针最高 glibc 需求 | `GLIBC_2.14` |
| C++ 探针标准库需求 | `GLIBCXX_3.4`、`GLIBCXX_3.4.20`、`CXXABI_1.3` |
| SDK 标准库提供的最高版本 | `GLIBCXX_3.4.20`、`CXXABI_1.3.8` |

这些是探针的实测结果，不是其他项目的兼容性保证。静态 ABI 检查和容器加载都不能替代 NILRT 真机验证；部署前应在目标镜像上确认动态依赖、符号和实际行为。
