# 构建 NI Linux Real-Time x64 库

`setup` 为 C/C++ 项目提供通用的 NI Linux Real-Time (NILRT) x64 构建工具链。它使用 Ubuntu 的 GCC 和 NI 2017 SDK 的 x64 目标 sysroot，在解包前校验归档的固定 SHA-256。`verify` 可单独检查共享库，不需要先运行 `setup`。SDK 不随仓库分发。

## 通用 C/C++ 入口：`setup`

使用 Ubuntu 24.04 x64 runner，需有 `gcc`、`g++`、`curl`、GNU `tar`、`bzip2` 和 `sha256sum`。下面的构建示例还使用 CMake 和 Ninja。若需要锁定到不可变引用，可以用发布提交的完整 SHA 替换 `v2`。

```yaml
jobs:
  build:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@v4
      - uses: NEVSTOP-LAB/build-nilrt/setup@v2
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
| `sdk-id` | SDK 配置标识：`nilrt-2017-x64` |
| `pkg-config` | 仅查询目标 `.pc` 文件的 `pkg-config` 包装脚本绝对路径 |

`setup` 不构建或发布任何产物。输出的路径在同一个 job 内有效；初次配置时应使用新的构建目录，不要复用宿主机的 CMake 缓存。调用方自行指定构建目标、依赖、安装路径、产物检查和上传步骤。

### 查找目标依赖与复用 SDK

以下增强功能需引用包含它们的完整提交 SHA 或后续发布标签；`v2.0.0` 不包含这些功能。

- 工具链让 CMake 的 `FindPkgConfig` 默认使用目标包装脚本。若项目使用 `pkg-config`，runner 仍需安装它；非 CMake 构建可直接调用 `pkg-config` 输出所指的脚本。脚本只在 sysroot 的 `usr/lib/pkgconfig`、`usr/share/pkgconfig` 和 `lib/pkgconfig` 查找，并忽略宿主机 `PKG_CONFIG_PATH`。需要额外依赖时，可先将其目标头文件、库和 `.pc` 文件按目标目录布局安装到 sysroot，或显式提供自己的 `PKG_CONFIG_EXECUTABLE`。直接调用宿主机的 `pkg-config` 不受工具链限制。
- 可选输入 `sdk-archive` 接受调用方准备好的 NI 2017 SDK 归档路径（绝对路径或相对于工作区），适合使用内部镜像、缓存或离线 runner。使用该输入时不联网下载，归档必须通过与默认下载相同的固定 SHA-256 校验；缺失或校验失败会直接报错，不会回退到网络。`setup` 不写入或删除该归档；缓存的填充与失效策略由调用方管理。

## 独立检查共享库 ABI：`verify`

使用 Linux runner 和 `binutils`，不需要 SDK、CMake 或 Docker。将 `<commit-sha>` 替换为包含 `verify` 的完整提交 SHA：

```yaml
- uses: NEVSTOP-LAB/build-nilrt/verify@<commit-sha>
  with:
    libraries: |
      stage/nilrt/lib/libexample.so
      stage/nilrt/lib/libdependency.so.1
```

`libraries` 每行一个文件路径，支持绝对路径或相对于工作区的路径。也可在本地检出本仓库后运行 `bash verify/check.sh <库路径>...`。检查 ELF64 x86-64 共享库格式及其直接需要的 `GLIBC`、`GLIBCXX` 和 `CXXABI` 版本上限（分别为 `2.17`、`3.4.20` 和 `1.3.8`）。不自动递归检查依赖，不证明目标系统提供每个符号，也不加载产物；请显式传入打包的依赖库并另做真机验证。

## 工具链 ABI 和验证范围

- glibc 目标基线是 **2.17**。工具链优先使用目标启动对象，并限制 CMake 在目标 sysroot 中查找库、头文件和包；宿主机程序仍在宿主机上查找。发布前应检查每个产物及其依赖的 ELF 架构、动态依赖和最高 `GLIBC_*` 需求。
- C++ 使用宿主机 G++，链接优先选用 SDK 的 `libstdc++.so.6` 和 `libgcc_s.so.1`，**不是**把 Ubuntu 的运行库视为旧目标可用。工具链默认设置 `_GLIBCXX_USE_CXX11_ABI=0`，因为 SDK 运行库没有新版 `std::string` ABI；这不限制 C++ 语言标准。跨库传递 C++ 类型时，相关对象必须使用相同 ABI。宿主机头文件提供的 API 不一定能在旧运行库上链接或运行。应检查产物的 `GLIBCXX_*`、`CXXABI_*` 等需求；不需要保留未解析符号的共享库可用 `-Wl,-z,defs` 提前发现链接错误。不要用宿主机 `ldd` 的成功代替目标验证。
- 本仓库 CI 用 `std::string` 和 C++ 异常实际构建并运行探针，记录所需的 `GLIBCXX_*`、`CXXABI_*` 以及 SDK 各自提供的最高版本；在 glibc 2.17 容器里验证实际加载的是 SDK 的 C++ 运行库。CI 还固定提交检出 CSM MassData 和 CSM C-Arguments，用本次构建的目标 MassData 库链接 C-Arguments，并在同基线容器验证加载。容器检查不等同于 NI Linux Real-Time：发布前仍须在支持的真机镜像上验证加载、运行时版本和实际行为。

在 Ubuntu 24.04 的 CI 中，C 和 C++ 探针的最高 glibc 符号需求分别为 `GLIBC_2.17` 和 `GLIBC_2.14`。该 C++ 探针需要 `GLIBCXX_3.4`、`GLIBCXX_3.4.20` 和 `CXXABI_1.3`；SDK 提供的最高版本分别是 `GLIBCXX_3.4.20` 和 `CXXABI_1.3.8`。这些是探针的实测结果，不是其他 C++ 项目的兼容性保证。

## 从 v1 迁移

v2 移除了根 Action，不支持 `NEVSTOP-LAB/build-nilrt@v2`。旧工作流继续引用 `@v1` 或 `@v1.0.0` 时不受影响。

[CSM MassData](https://github.com/NEVSTOP-LAB/CSM-MassData-Parameter-Support) 迁移时，改用上面的 `setup@v2`，将示例中的 `cmake -S .` 改为 `cmake -S core`，并按项目需要自行检查、打包和上传产物。`setup` 不接收 `source-directory`，也不再生成旧版 `package/` 布局。
