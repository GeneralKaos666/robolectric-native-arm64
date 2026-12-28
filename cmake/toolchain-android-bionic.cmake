# Experimental toolchain: build libandroid_runtime.so against Android bionic
# (NDK sysroot) instead of glibc. Target: aarch64 Android, API 36.
#
#   cmake -S . -B build/bionic -G Ninja \
#         -DCMAKE_TOOLCHAIN_FILE=cmake/toolchain-android-bionic.cmake \
#         -DRA64_ANDROID_NDK=/path/to/android-ndk \
#         -DRA64_HOST_TOOLS_DIR=/path/to/native/build/bin
#
# The AOSP sources are still resolved with the host linux_glibc variant (so
# the source list stays the host runtime's), but compiled with -U__ANDROID__
# against bionic headers: host code paths compile, bionic provides the libc.

set(RA64_TOOLCHAIN TRUE)
set(RA64_BIONIC TRUE)
set(RA64_ARCH arm64)
set(RA64_API 36 CACHE STRING "Android API level for the bionic toolchain")

if(NOT RA64_ANDROID_NDK)
  if(DEFINED ENV{RA64_ANDROID_NDK})
    set(RA64_ANDROID_NDK "$ENV{RA64_ANDROID_NDK}")
  elseif(DEFINED ENV{ANDROID_NDK_HOME})
    set(RA64_ANDROID_NDK "$ENV{ANDROID_NDK_HOME}")
  elseif(DEFINED ENV{ANDROID_NDK_ROOT})
    set(RA64_ANDROID_NDK "$ENV{ANDROID_NDK_ROOT}")
  else()
    message(FATAL_ERROR "set -DRA64_ANDROID_NDK or ANDROID_NDK_HOME to an Android NDK (r30+)")
  endif()
endif()
if(CMAKE_TOOLCHAIN_FILE STREQUAL "" AND NOT RA64_ANDROID_NDK)
  message(FATAL_ERROR "RA64_ANDROID_NDK is empty")
endif()

file(GLOB _ra64_ndk_tcs "${RA64_ANDROID_NDK}/toolchains/llvm/prebuilt/*")
set(_ra64_tc "")
foreach(_c IN LISTS _ra64_ndk_tcs)
  if(EXISTS "${_c}/bin/clang" AND EXISTS "${_c}/bin/clang++")
    set(_ra64_tc "${_c}")
    break()
  endif()
endforeach()
if(NOT _ra64_tc)
  message(FATAL_ERROR "no clang found under ${RA64_ANDROID_NDK}/toolchains/llvm/prebuilt/*")
endif()
set(_ra64_sysroot "${_ra64_tc}/sysroot")
set(_ra64_libdir "${_ra64_sysroot}/usr/lib/aarch64-linux-android")
set(_ra64_cxxinc "${_ra64_sysroot}/usr/include/c++/v1")
if(NOT EXISTS "${_ra64_libdir}/libc++_static.a")
  message(FATAL_ERROR "NDK libc++_static.a not found at ${_ra64_libdir}")
endif()

set(RA64_TRIPLE "aarch64-linux-android${RA64_API}")
set(RA64_SYSROOT "${_ra64_sysroot}" CACHE PATH "NDK bionic sysroot")
set(RA64_RUNTIMES "${_ra64_libdir}" CACHE PATH "NDK libc++ directory")
set(RA64_GLIBC_FLOOR "" CACHE STRING "unused for bionic")

file(GLOB _ra64_ubsan "${_ra64_tc}/lib/clang/*/lib/linux/libclang_rt.ubsan_minimal-aarch64-android.a")
if(_ra64_ubsan)
  list(GET _ra64_ubsan 0 RA64_UBSAN_MINIMAL_TOOLCHAIN)
  set(RA64_UBSAN_MINIMAL_RUNTIME "${RA64_UBSAN_MINIMAL_TOOLCHAIN}" CACHE FILEPATH "")
endif()

set(CMAKE_C_COMPILER "${_ra64_tc}/bin/clang")
set(CMAKE_CXX_COMPILER "${_ra64_tc}/bin/clang++")
set(CMAKE_ASM_COMPILER "${_ra64_tc}/bin/clang")
set(CMAKE_C_COMPILER_TARGET "${RA64_TRIPLE}")
set(CMAKE_CXX_COMPILER_TARGET "${RA64_TRIPLE}")
set(CMAKE_ASM_COMPILER_TARGET "${RA64_TRIPLE}")
set(CMAKE_SYSROOT "${_ra64_sysroot}")
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

set(CMAKE_C_FLAGS_INIT "-U__ANDROID__ -D__BIONIC_HOST_BUILD__=1 -Wno-unknown-warning-option")
set(CMAKE_CXX_FLAGS_INIT "-U__ANDROID__ -D__BIONIC_HOST_BUILD__=1 -Wno-unknown-warning-option -nostdinc++ -isystem ${_ra64_cxxinc}")
set(CMAKE_ASM_FLAGS_INIT "-U__ANDROID__ -D__BIONIC_HOST_BUILD__=1")
foreach(_kind EXE SHARED MODULE)
  set(CMAKE_${_kind}_LINKER_FLAGS_INIT "-fuse-ld=lld")
endforeach()

set(ENV{RA64_TRIPLE} "${RA64_TRIPLE}")
set(ENV{RA64_BIONIC} "1")
set(ENV{RA64_LIBCXX_INCLUDE} "${_ra64_cxxinc}")
set(ENV{RA64_RUST_TARGET} "aarch64-linux-android")

set(RA64_C_FLAGS "--target=${RA64_TRIPLE} --sysroot=${_ra64_sysroot} -U__ANDROID__ -D__BIONIC_HOST_BUILD__=1")
set(RA64_CXX_FLAGS "--target=${RA64_TRIPLE} --sysroot=${_ra64_sysroot} -U__ANDROID__ -D__BIONIC_HOST_BUILD__=1 -nostdinc++ -isystem ${_ra64_cxxinc}")
set(RA64_LINK_FLAGS "--target=${RA64_TRIPLE} --sysroot=${_ra64_sysroot} -fuse-ld=lld")

set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)

include("${CMAKE_CURRENT_LIST_DIR}/ra64_link_policy.cmake")
