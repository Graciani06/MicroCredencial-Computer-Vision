cmake_minimum_required(VERSION 3.16)
project(orbslam_video)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_BUILD_TYPE Release)
set(CMAKE_CXX_FLAGS_RELEASE "-O3 -march=native")    # igual que ORB-SLAM3 (Eigen necesita las mismas opciones)

# ORB-SLAM3 y sus dependencias, descargados y compilados con clase_12/orbslam3/descargar_orbslam3.sh
set(TOOLS ${CMAKE_CURRENT_SOURCE_DIR}/../../orbslam3/tools)
set(ORBSLAM3 ${TOOLS}/src/ORB_SLAM3-master)
if(NOT EXISTS ${ORBSLAM3}/lib/libORB_SLAM3.so)
    message(FATAL_ERROR "ORB-SLAM3 not found. Run clase_12/orbslam3/descargar_orbslam3.sh first")
endif()

find_package(OpenCV REQUIRED)
list(APPEND CMAKE_PREFIX_PATH ${TOOLS}/env)            # Eigen, GL y Wayland que pide Pangolin
find_package(Pangolin REQUIRED PATHS ${TOOLS}/pangolin NO_DEFAULT_PATH)

add_executable(orbslam_video orbslam_video.cpp)
target_include_directories(orbslam_video PRIVATE ${ORBSLAM3} ${ORBSLAM3}/include ${ORBSLAM3}/include/CameraModels
                           ${ORBSLAM3}/Thirdparty/Sophus)
target_include_directories(orbslam_video SYSTEM PRIVATE ${TOOLS}/env/include/eigen3)
target_compile_options(orbslam_video PRIVATE -idirafter ${TOOLS}/env/include)        # boost, sin tapar el sistema
target_link_libraries(orbslam_video PRIVATE ${ORBSLAM3}/lib/libORB_SLAM3.so ${OpenCV_LIBS} ${Pangolin_LIBRARIES})
target_link_options(orbslam_video PRIVATE -L${TOOLS}/env/lib -Wl,-rpath-link,${TOOLS}/env/lib)
set_target_properties(orbslam_video PROPERTIES BUILD_RPATH
                      "${ORBSLAM3}/lib;${ORBSLAM3}/Thirdparty/DBoW2/lib;${ORBSLAM3}/Thirdparty/g2o/lib;${TOOLS}/pangolin/lib;${TOOLS}/env/lib")
target_compile_definitions(orbslam_video PRIVATE ORBSLAM3_VOCABULARY="${ORBSLAM3}/Vocabulary/ORBvoc.txt"
                           EGL_VENDOR_DIR="${TOOLS}/env/share/glvnd/egl_vendor.d")
