# Build and install only the LLVM development SDK and the tools required by
# ISPC and OSL.  The distribution target follows dependencies of these
# components without building LLVM's full standalone tool suite.
set(LLVM_DISTRIBUTION_COMPONENTS
  clang
  clang-cmake-exports
  clang-headers
  clang-libraries
  clang-resource-headers
  cmake-exports
  llvm-as
  llvm-config
  llvm-headers
  llvm-libraries
  llvm-link
  CACHE STRING "LLVM components required by bext consumers"
)
