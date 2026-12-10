# CMake toolchain of the windows image: MSVC (cl.exe from msvc-wine) running under Wine, and tests run with Wine.
# The image sets the CMAKE_TOOLCHAIN_FILE environment variable to this file, so projects need no extra arguments.
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR AMD64)

set(CMAKE_C_COMPILER cl)
set(CMAKE_CXX_COMPILER cl)

# Store debug info in the object files (/Z7). The default /Zi needs the mspdbsrv.exe server, which is unreliable
# under Wine. Needs policy CMP0141, which is NEW in projects that require CMake 3.25.
set(CMAKE_MSVC_DEBUG_INFORMATION_FORMAT Embedded)

# CTest runs the test executables through Wine
find_program(VL_WINE NAMES wine wine64 REQUIRED)
set(CMAKE_CROSSCOMPILING_EMULATOR "${VL_WINE}")
