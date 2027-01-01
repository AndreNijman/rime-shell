cmake_minimum_required(VERSION 3.22)
project(rimecamera CXX C)
include(ExternalProject)

# JPEGs are written by libjpeg-turbo, from its own release. It can't be a part of another project's build, so it has its own.
ExternalProject_Add(jpeg
    URL https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.1.2/libjpeg-turbo-3.1.2.tar.gz
    URL_HASH SHA256=8f0012234b464ce50890c490f18194f913a7b1f4e6a03d6644179fa0f867d0cf
    DOWNLOAD_EXTRACT_TIMESTAMP OFF
    CMAKE_ARGS -DCMAKE_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE} -DANDROID_ABI=${ANDROID_ABI} -DANDROID_PLATFORM=${ANDROID_PLATFORM}
        -DCMAKE_BUILD_TYPE=Release -DENABLE_SHARED=OFF -DWITH_TURBOJPEG=OFF -DWITH_TOOLS=OFF -DWITH_TESTS=OFF -DCMAKE_INSTALL_PREFIX=<INSTALL_DIR> -DCMAKE_INSTALL_LIBDIR=lib
        -DCMAKE_MAKE_PROGRAM=${CMAKE_MAKE_PROGRAM} -DCMAKE_POSITION_INDEPENDENT_CODE=ON
    BUILD_BYPRODUCTS <INSTALL_DIR>/lib/libjpeg.a)
ExternalProject_Get_Property(jpeg INSTALL_DIR)

# Everything after the raw frame is what Rime's own Camera app uses, from the same files.
set(SHARED ${CMAKE_CURRENT_SOURCE_DIR}/../../../../../../src/native/camera)
set(SHADERS ${CMAKE_CURRENT_BINARY_DIR}/glass-shaders.h)
file(GLOB GLASS CONFIGURE_DEPENDS ${SHARED}/shaders/*.frag)
add_custom_command(OUTPUT ${SHADERS} COMMAND sh ${SHARED}/glass-shaders.sh ${SHADERS} DEPENDS ${SHARED}/glass-shaders.sh ${GLASS})
set(PARTS)
foreach(f burst develop align merge look finish files formats match clock glass)
    list(APPEND PARTS ${SHARED}/${f}.cpp)
endforeach()
add_library(rimecamera SHARED jni.cpp ${PARTS} ${SHADERS})
add_dependencies(rimecamera jpeg)
target_compile_features(rimecamera PRIVATE cxx_std_20)
# Always fast: a photo made by a build for finding faults would take a minute.
target_compile_options(rimecamera PRIVATE -O3 -ffast-math -fno-finite-math-only -Wall -Wextra -fvisibility=hidden)
target_include_directories(rimecamera PRIVATE ${SHARED} ${CMAKE_CURRENT_BINARY_DIR} ${INSTALL_DIR}/include)
target_link_libraries(rimecamera PRIVATE ${INSTALL_DIR}/lib/libjpeg.a GLESv3 EGL jnigraphics log)
target_link_options(rimecamera PRIVATE -Wl,-z,relro,-z,now -Wl,--gc-sections)
