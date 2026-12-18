# Include guard
if (DEFINED _PACKAGING_CMAKE_ALREADY_INCLUDED)
    return()
endif ()
set(_PACKAGING_CMAKE_ALREADY_INCLUDED TRUE)

include(${CMAKE_CURRENT_LIST_DIR}/PrettyColors.cmake)

# Runtime libraries GLFW and OpenGL load with dlopen. dpkg-shlibdeps only sees the libraries an executable links, so a
# GUI package lists these itself. Both the X11 and the Wayland backend, GLFW picks one at startup.
set(VL_PACKAGE_GUI_DEPENDS
    libx11-6 libx11-xcb1 libxcursor1 libxext6 libxi6 libxinerama1 libxrandr2 libxrender1 libxxf86vm1
    libwayland-client0 libwayland-cursor0 libwayland-egl1 libxkbcommon0
    libgl1 libegl1 libgl1-mesa-dri
)

#[[
vl_package_app: installs the executables of an app and makes it a Debian package, <name>_<version>_<arch>.deb. On
Windows it makes a portable ZIP instead (not tested yet, see "Windows" in the README).

    vl_package_app(
        TARGETS <target>...          Executables, installed in /usr/bin
        [NAME <name>]                Package name, lower case. Default: PROJECT_NAME in lower case
        [VERSION <x.y.z>]            Default: PROJECT_VERSION, or 0.0.0 if project() has none
        [SUMMARY <text>]             One line description. Default: PROJECT_DESCRIPTION
        [CONTACT <text>]             Maintainer field. Default: "<NAME> <NAME@localhost>"
        [GUI]                        Adds a launcher entry and the runtime libraries of GLFW and OpenGL
        [DISPLAY_NAME <text>]        Name in the launcher. Default: PROJECT_NAME
        [ICON <file>]                .svg or .png shown in the launcher
        [CATEGORIES <list>]          Launcher categories. Default: Utility
        [DEPENDS <package>...]       Extra Debian dependencies, for what the executables do not link directly
        [CONTROL_EXTRA <file>...]    Maintainer scripts (postinst, prerm, ...) and conffiles
    )

The version gets the time and hash of the last commit appended (1.2.0+20261218140000.abc1234), so apt sees every newer
commit as an upgrade. Everything goes in the install component <name>, so the install rules of fetched libraries stay
out of the package; add your own files to it with install(... COMPONENT <name>).

Build the package with VelyraBuildUtils/ci/package.sh, or install the app with VelyraBuildUtils/ci/install.sh.
Only the top level project is packaged: an app included in another project with add_subdirectory does nothing here.
]]
function(vl_package_app)
    cmake_parse_arguments(PARSE_ARGV 0 ARG
        "GUI"
        "NAME;VERSION;SUMMARY;CONTACT;DISPLAY_NAME;ICON"
        "TARGETS;CATEGORIES;DEPENDS;CONTROL_EXTRA")

    if (NOT PROJECT_IS_TOP_LEVEL)
        return()
    endif ()
    if (ARG_UNPARSED_ARGUMENTS)
        message(FATAL_ERROR "vl_package_app: unknown arguments ${ARG_UNPARSED_ARGUMENTS}")
    endif ()
    if (NOT ARG_TARGETS)
        message(FATAL_ERROR "vl_package_app: TARGETS is required")
    endif ()
    foreach (target IN LISTS ARG_TARGETS)
        if (NOT TARGET ${target})
            message(FATAL_ERROR "vl_package_app: ${target} is not a target")
        endif ()
    endforeach ()

    # Defaults
    if (NOT ARG_NAME)
        string(TOLOWER "${PROJECT_NAME}" ARG_NAME)
    endif ()
    if (NOT ARG_NAME MATCHES "^[a-z0-9][a-z0-9.+-]+$")
        message(FATAL_ERROR "vl_package_app: '${ARG_NAME}' is not a valid Debian package name, use lower case letters, digits, '-', '+' and '.'")
    endif ()
    if (NOT ARG_VERSION)
        set(ARG_VERSION "${PROJECT_VERSION}")
    endif ()
    if (NOT ARG_VERSION)
        set(ARG_VERSION 0.0.0)
        message(STATUS "${Yellow}vl_package_app: no version, using 0.0.0. Add one with project(${PROJECT_NAME} VERSION x.y.z)${ColorReset}")
    endif ()
    if (NOT ARG_SUMMARY)
        set(ARG_SUMMARY "${PROJECT_DESCRIPTION}")
    endif ()
    if (NOT ARG_SUMMARY)
        set(ARG_SUMMARY "${PROJECT_NAME}")
    endif ()
    if (NOT ARG_CONTACT)
        set(ARG_CONTACT "${ARG_NAME} <${ARG_NAME}@localhost>")
    endif ()
    if (NOT ARG_DISPLAY_NAME)
        set(ARG_DISPLAY_NAME "${PROJECT_NAME}")
    endif ()
    if (NOT ARG_CATEGORIES)
        set(ARG_CATEGORIES Utility)
    endif ()

    include(GNUInstallDirs)
    set(component ${ARG_NAME})

    install(TARGETS ${ARG_TARGETS} RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR} COMPONENT ${component})

    # Launcher entry, Exec is the first target. Linux only, Windows has no use for a .desktop file or an .svg/.png icon
    if (ARG_GUI AND NOT WIN32)
        list(GET ARG_TARGETS 0 main_target)
        set(icon_line "")
        if (ARG_ICON)
            get_filename_component(icon_path "${ARG_ICON}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
            get_filename_component(icon_extension "${icon_path}" LAST_EXT)
            string(TOLOWER "${icon_extension}" icon_extension)
            if (icon_extension STREQUAL ".svg")
                set(icon_destination ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
            elseif (icon_extension STREQUAL ".png")
                set(icon_destination ${CMAKE_INSTALL_DATADIR}/pixmaps)
            else ()
                message(FATAL_ERROR "vl_package_app: ICON must be a .svg or .png file")
            endif ()
            install(FILES "${icon_path}" DESTINATION ${icon_destination} RENAME ${ARG_NAME}${icon_extension} COMPONENT ${component})
            set(icon_line "Icon=${ARG_NAME}\n")
        endif ()
        list(JOIN ARG_CATEGORIES ";" categories)
        set(desktop_file "${CMAKE_BINARY_DIR}/vl-package/${ARG_NAME}.desktop")
        file(GENERATE OUTPUT "${desktop_file}" CONTENT
"[Desktop Entry]
Type=Application
Name=${ARG_DISPLAY_NAME}
Comment=${ARG_SUMMARY}
Exec=$<TARGET_FILE_NAME:${main_target}>
${icon_line}Terminal=false
Categories=${categories};
")
        install(FILES "${desktop_file}" DESTINATION ${CMAKE_INSTALL_DATADIR}/applications COMPONENT ${component})
    endif ()

    # Lets ci/install.sh install only this component when it installs without apt
    file(WRITE "${CMAKE_BINARY_DIR}/vl-package/component" "${component}\n")

    # Version: x.y.z+<commit time>.<hash>
    set(package_version "${ARG_VERSION}")
    find_package(Git QUIET)
    if (GIT_FOUND)
        execute_process(
            COMMAND ${GIT_EXECUTABLE} log -1 --date=format:%Y%m%d%H%M%S --format=%cd.%h
            WORKING_DIRECTORY ${PROJECT_SOURCE_DIR}
            OUTPUT_VARIABLE git_version OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
        if (git_version)
            string(APPEND package_version "+${git_version}")
        endif ()
    endif ()

    set(depends ${ARG_DEPENDS})
    if (ARG_GUI)
        list(PREPEND depends ${VL_PACKAGE_GUI_DEPENDS})
    endif ()

    set(CPACK_INSTALL_CMAKE_PROJECTS "${CMAKE_BINARY_DIR};${PROJECT_NAME};${component};/")
    set(CPACK_STRIP_FILES ON)
    set(CPACK_PACKAGE_NAME ${ARG_NAME})
    set(CPACK_PACKAGE_VERSION ${package_version})
    set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "${ARG_SUMMARY}")
    set(CPACK_PACKAGE_CONTACT "${ARG_CONTACT}")

    if (WIN32)
        # Not tested yet: a portable <name>-<version>-windows.zip with bin/<app>.exe. See "Windows" in the README for
        # what a real Windows package still needs. DEPENDS and CONTROL_EXTRA are Debian only.
        set(CPACK_GENERATOR ZIP)
        set(CPACK_PACKAGE_FILE_NAME "${ARG_NAME}-${package_version}-windows")
    else ()
        set(CPACK_GENERATOR DEB)
        set(CPACK_INSTALL_PREFIX /usr)
        set(CPACK_SET_DESTDIR ON) # So files installed with an absolute destination, such as /etc, end up in the package
        set(CPACK_DEBIAN_FILE_NAME DEB-DEFAULT)
        set(CPACK_DEBIAN_PACKAGE_SECTION misc)
        set(CPACK_DEBIAN_PACKAGE_SHLIBDEPS ON) # Finds the packages of the libraries the executables link
        if (depends)
            list(REMOVE_DUPLICATES depends)
            string(JOIN ", " CPACK_DEBIAN_PACKAGE_DEPENDS ${depends})
        endif ()
        if (ARG_CONTROL_EXTRA)
            set(CPACK_DEBIAN_PACKAGE_CONTROL_STRICT_PERMISSION ON)
            set(CPACK_DEBIAN_PACKAGE_CONTROL_EXTRA ${ARG_CONTROL_EXTRA})
        endif ()
    endif ()
    include(CPack)

    if (WIN32)
        message(STATUS "${Green}Package: ${ARG_NAME} ${package_version}, build it with cpack --config ${CMAKE_BINARY_DIR}/CPackConfig.cmake${ColorReset}")
    else ()
        message(STATUS "${Green}Package: ${ARG_NAME} ${package_version}, build it with VelyraBuildUtils/ci/package.sh${ColorReset}")
    endif ()
endfunction()
