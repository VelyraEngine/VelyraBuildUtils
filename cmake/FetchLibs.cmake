# Include guard
if (DEFINED _FETCH_LIBS_CMAKE_ALREADY_INCLUDED)
    return()
endif ()
set(_FETCH_LIBS_CMAKE_ALREADY_INCLUDED TRUE)

include(FetchContent)
include(${CMAKE_CURRENT_LIST_DIR}/PrettyColors.cmake)

# Optional third argument: git tag/branch to fetch when no local version exists (defaults to main)
function(vl_include_or_fetch lib_name output_lib_root)
    if (ARGC GREATER 2)
        set(git_tag ${ARGV2})
    else()
        set(git_tag main)
    endif()

    if (NOT TARGET ${lib_name})
        message(STATUS "Including ${lib_name}")
        # Assume the local version is in a child folder and that the name of the library is the same as the folder name
        set(lib_root ${CMAKE_CURRENT_SOURCE_DIR}/../${lib_name})

        # Locally available?
        if (EXISTS ${lib_root})
            message(STATUS "Using local version of ${lib_name}")
            add_subdirectory(${lib_root} ${CMAKE_BINARY_DIR}/${lib_name})

        else()
            message(STATUS "Cloning ${lib_name} from git (${git_tag})")
            FetchContent_Declare(
                ${lib_name}
                GIT_REPOSITORY https://github.com/VelyraEngine/${lib_name}.git
                GIT_SHALLOW TRUE
                GIT_TAG ${git_tag}
                GIT_PROGRESS TRUE
            )
            FetchContent_MakeAvailable(${lib_name})
        endif()
        set(${output_lib_root} ${lib_root} PARENT_SCOPE)
    endif()
endfunction()

function(vl_find_or_fetch package_name url git_tag)
    include(FetchContent)

    if (VL_USE_SYSTEM_LIBS)
        find_package(${package_name} QUIET CONFIG)
    endif ()

    if (${package_name}_FOUND)
        message(STATUS "${Green}Using system-installed ${package_name}${ColorReset}")
        return()
    endif()

    if (VL_USE_SYSTEM_LIBS)
        message(STATUS "${Yellow}Fetching ${package_name} from ${url}, consider installing it for faster CMake configuration${ColorReset}")
    else ()
        message(STATUS "${Yellow}Fetching ${package_name} from ${url} (VL_USE_SYSTEM_LIBS is OFF)${ColorReset}")
    endif ()

    # SYSTEM (CMake 3.25+): the include directories of fetched third-party libraries are passed as system includes
    # (-isystem, /external:I), so the strict warnings of Velyra targets are not reported for their headers. A
    # system-installed package found above is an imported target, which CMake already treats as SYSTEM.
    FetchContent_Declare(
        ${package_name}
        GIT_REPOSITORY ${url}
        GIT_TAG        ${git_tag}
        GIT_SHALLOW    TRUE
        GIT_PROGRESS   TRUE
        SYSTEM
    )

    FetchContent_GetProperties(${package_name})
    if(NOT ${package_name}_POPULATED)
        FetchContent_MakeAvailable(${package_name})
    endif()
endfunction()

function(vl_fetch_gtest)
    # Velyra tests use GTest only. gmock also fails to build with MSVC when fetched: there it compiles the GTest sources
    # itself, using the variable gtest_SOURCE_DIR, which FetchContent points at the repo root instead of googletest/.
    # Normal variables override the options of googletest (policy CMP0077), these only apply to this fetch.
    set(BUILD_GMOCK OFF)
    set(INSTALL_GTEST OFF)
    vl_find_or_fetch(
        GTest
        https://github.com/google/googletest.git
        v1.14.0
    )
endfunction()

function(vl_fetch_glfw)
    vl_find_or_fetch(
        glfw3
        https://github.com/glfw/glfw.git
        master
    )
endfunction()

function(vl_fetch_glm)
    vl_find_or_fetch(
        glm
        https://github.com/g-truc/glm.git
        master
    )
endfunction()

function(vl_fetch_fmt)
    vl_find_or_fetch(
        fmt
        https://github.com/fmtlib/fmt.git
        master
    )
endfunction()

function(vl_fetch_spdlog)
    vl_find_or_fetch(
        spdlog
        https://github.com/gabime/spdlog.git
        v1.17.0
    )
endfunction()

function(vl_fetch_nlohmann_json)
    vl_find_or_fetch(
        nlohmann_json
        https://github.com/nlohmann/json.git
        develop
    )
endfunction()
