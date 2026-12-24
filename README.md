# Build NILRT x64

Build and verify the CSM MassData shared library for NI Linux Real-Time x64 (NILRT). This composite action uses Ubuntu GCC and the target sysroot from the 2017 SDK. It verifies the SDK download against a pinned SHA-256, checks the ELF file and its dependencies, and loads it in a glibc 2.17 container. The SDK is downloaded at build time and is not included in this repository.

## Usage

Run on an Ubuntu 24.04 x64 runner with GCC, CMake, Ninja, binutils, curl, GNU tar, and Docker. Check out the MassData source before invoking the action:

```yaml
jobs:
  build:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@v4
      - uses: NEVSTOP-LAB/build-nilrt@v1
        with:
          source-directory: core
```

`source-directory` is relative to the caller workspace and defaults to `core`. The source must follow the [CSM MassData](https://github.com/NEVSTOP-LAB/CSM-MassData-Parameter-Support) CMake install layout and C ABI. This is not a general-purpose NILRT SDK installer or CMake action.

The action writes the two shared-library names to `package/nilinuxrt64/` and the public header to `package/include/`. It does not upload those files or push to Git. The calling workflow controls publication. Container checks do not replace validation on real NILRT hardware.

Use the full release commit SHA instead of `v1` if you need an immutable reference.
