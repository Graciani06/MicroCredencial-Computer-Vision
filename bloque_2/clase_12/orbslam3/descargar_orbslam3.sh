#!/usr/bin/env bash
# Descarga y compila ORB-SLAM3 con su visor (Pangolin). No instala nada en el sistema: todo queda dentro de la
# carpeta tools, junto a este script. Usa el OpenCV del sistema (OpenCV 5) y saca el resto de conda-forge.
#
#   tools/env        Eigen, Boost, OpenSSL, GLEW, Mesa (OpenGL por software) y Wayland, de conda-forge
#   tools/pangolin   Pangolin compilado (el visor 3D de ORB-SLAM3)
#   tools/src        codigo de Pangolin y de ORB-SLAM3. ORB-SLAM3 se compila en tools/src/ORB_SLAM3-master/lib
#
#   ../data          las secuencias de ejemplo (video y calibracion), del release del curso en GitHub
#
# Uso:      ./descargar_orbslam3.sh
# Despues:  compilar practicas/orbslam_video con cmake (su CMakeLists.txt ya apunta aqui)
# Borrar:   rm -rf tools
#
# Tarda entre 10 y 20 minutos. Compila con 2 hilos para no quedarse sin memoria. Se puede cambiar con
# JOBS=4 ./descargar_orbslam3.sh si el ordenador tiene memoria de sobra (unos 3 GB por hilo).
set -e

cd "$(dirname "$0")"
TOOLS="$PWD/tools"
SRC="$TOOLS/src"
ORB="$SRC/ORB_SLAM3-master"
JOBS="${JOBS:-2}"

download() {
    # En el contenedor no hay wget ni curl, se descarga con python
    python3 -c "import sys, urllib.request; urllib.request.urlretrieve(sys.argv[1], sys.argv[2])" "$1" "$2"
}

mkdir -p "$TOOLS/home" "$TOOLS/cache" "$TOOLS/tmp" "$SRC"
export HOME="$TOOLS/home" XDG_CACHE_HOME="$TOOLS/cache" TMPDIR="$TOOLS/tmp"
export CONDA_PKGS_DIRS="$TOOLS/root/pkgs" MAMBA_ROOT_PREFIX="$TOOLS/root"

# 1. Dependencias de conda-forge. Las cabeceras de tools/env se pasan con -idirafter para que no tapen las del
#    sistema (sobre todo las de OpenCV)
if [ ! -f "$TOOLS/env/include/eigen3/Eigen/Core" ]; then
    if [ ! -x "$TOOLS/bin/micromamba" ]; then
        echo "Descargando micromamba..."
        download "https://micro.mamba.pm/api/micromamba/linux-64/latest" "$TOOLS/micromamba.tar.bz2"
        tar -xjf "$TOOLS/micromamba.tar.bz2" -C "$TOOLS" bin/micromamba
        rm "$TOOLS/micromamba.tar.bz2"
    fi
    echo "Descargando dependencias de conda-forge..."
    "$TOOLS/bin/micromamba" create -y -q -p "$TOOLS/env" -c conda-forge eigen=3.4 libboost-devel openssl glew \
        mesa-llvmpipe libegl libgl libgl-devel libegl-devel libopengl-devel libglx-devel \
        wayland wayland-protocols libxkbcommon libdecor
    "$TOOLS/bin/micromamba" clean -a -y -q
else
    echo "Dependencias ya descargadas en $TOOLS/env"
fi

# 2. Pangolin, solo con lo que usa el visor de ORB-SLAM3 y con ventanas de Wayland
if [ ! -d "$TOOLS/pangolin/lib/cmake/Pangolin" ]; then
    echo "Descargando y compilando Pangolin..."
    if [ ! -d "$SRC/Pangolin-0.9.3" ]; then
        download "https://github.com/stevenlovegrove/Pangolin/archive/refs/tags/v0.9.3.tar.gz" "$TOOLS/tmp/pangolin.tar.gz"
        tar -xzf "$TOOLS/tmp/pangolin.tar.gz" -C "$SRC"
        rm "$TOOLS/tmp/pangolin.tar.gz"
    fi
    mkdir -p "$SRC/Pangolin-0.9.3/build"
    cd "$SRC/Pangolin-0.9.3/build"
    PKG_CONFIG_PATH="$TOOLS/env/lib/pkgconfig:$TOOLS/env/share/pkgconfig" cmake .. -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_PREFIX_PATH="$TOOLS/env" -DCMAKE_INSTALL_PREFIX="$TOOLS/pangolin" \
        -DCMAKE_SHARED_LINKER_FLAGS="-L$TOOLS/env/lib -Wl,-rpath-link,$TOOLS/env/lib" \
        -DCMAKE_INSTALL_RPATH="$TOOLS/pangolin/lib;$TOOLS/env/lib" \
        -DBUILD_TOOLS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_PANGOLIN_PYTHON=OFF -DBUILD_PANGOLIN_FFMPEG=OFF \
        -DBUILD_PANGOLIN_LIBPNG=OFF -DBUILD_PANGOLIN_LIBJPEG=OFF -DBUILD_PANGOLIN_LIBTIFF=OFF \
        -DBUILD_PANGOLIN_LIBOPENEXR=OFF -DBUILD_PANGOLIN_LIBRAW=OFF -DBUILD_PANGOLIN_LZ4=OFF \
        -DBUILD_PANGOLIN_ZSTD=OFF -DBUILD_PANGOLIN_REALSENSE2=OFF -DBUILD_PANGOLIN_OPENNI2=OFF \
        -DBUILD_PANGOLIN_DEPTHSENSE=OFF -DBUILD_PANGOLIN_V4L=OFF -DBUILD_PANGOLIN_X11=OFF
    nice make -j"$JOBS"
    make install
    cd "$TOOLS/.."
else
    echo "Pangolin ya compilado en $TOOLS/pangolin"
fi

# 3. Codigo de ORB-SLAM3 y parches para compilar con OpenCV 5 y C++17
if [ ! -d "$ORB" ]; then
    echo "Descargando ORB-SLAM3..."
    download "https://github.com/UZ-SLAMLab/ORB_SLAM3/archive/refs/heads/master.tar.gz" "$TOOLS/tmp/orbslam3.tar.gz"
    tar -xzf "$TOOLS/tmp/orbslam3.tar.gz" -C "$SRC"
    rm "$TOOLS/tmp/orbslam3.tar.gz"
    # Los ejemplos ocupan mas de 1 GB y no se usan
    rm -rf "$ORB/Examples" "$ORB/Examples_old"

    echo "Aplicando parches..."
    python3 - "$ORB" <<'PY'
import sys, glob
orb = sys.argv[1]

def patch(path, old, new, count=1):
    s = open(path).read()
    assert s.count(old) == count, f"{path}: no se encuentra {old!r}"
    open(path, "w").write(s.replace(old, new))

# Aceptar cualquier version de OpenCV (el codigo original pide la 4)
patch(orb + "/Thirdparty/DBoW2/CMakeLists.txt", "find_package(OpenCV 4 QUIET)", "find_package(OpenCV REQUIRED)")
patch(orb + "/CMakeLists.txt", "find_package(OpenCV 4.4)", "find_package(OpenCV REQUIRED)")
# C++17, necesario para OpenCV 5
s = open(orb + "/CMakeLists.txt").read().replace('-std=c++11"', '-std=c++17"')
# Sin los ejemplos
s = s[:s.index("# Build examples")]
open(orb + "/CMakeLists.txt", "w").write(s)

# En OpenCV 5 cambia la cabecera de features2d y undistortPoints pasa al modulo geometry
for f in glob.glob(orb + "/**/*.h", recursive=True) + glob.glob(orb + "/**/*.cc", recursive=True) + \
         glob.glob(orb + "/**/*.cpp", recursive=True) + glob.glob(orb + "/**/*.hpp", recursive=True):
    s = open(f, errors="ignore").read()
    if "opencv2/features2d/features2d.hpp" in s:
        open(f, "w").write(s.replace("opencv2/features2d/features2d.hpp", "opencv2/features2d.hpp"))
for f in ["/src/Frame.cc", "/src/CameraModels/KannalaBrandt8.cpp"]:
    s = open(orb + f).read()
    i = s.index("#include")
    open(orb + f, "w").write(s[:i] + "#include <opencv2/geometry.hpp>\n" + s[i:])

# En C++17 no se puede hacer ++ sobre un bool
patch(orb + "/src/LoopClosing.cc", "mnFullBAIdx++;", "mnFullBAIdx = true;", count=3)

# Salir con ESC desde la imagen o desde el visor 3D, igual que el boton Stop
patch(orb + "/src/Viewer.cc", "        cv::waitKey(mT);\n",
      "        if (cv::waitKey(mT) == 27 || pangolin::ShouldQuit())   // ESC en la imagen o en el visor 3D\n"
      "            menuStop = true;\n")

# En estereo rectificado, mostrar tambien la imagen derecha con los puntos que tienen pareja
patch(orb + "/include/FrameDrawer.h",
      "    cv::Mat DrawRightFrame(float imageScale=1.f);\n",
      "    cv::Mat DrawRightFrame(float imageScale=1.f);\n"
      "    // Imagen derecha de un par estereo rectificado con sus correspondencias\n"
      "    cv::Mat DrawStereoRight(float imageScale=1.f);\n")
patch(orb + "/include/FrameDrawer.h",
      "    std::vector<float> mvCurrentDepth;\n",
      "    std::vector<float> mvCurrentDepth;\n"
      "    std::vector<float> mvuRightDraw;\n")
patch(orb + "/src/FrameDrawer.cc",
      "    pTracker->mImGray.copyTo(mIm);\n",
      "    pTracker->mImGray.copyTo(mIm);\n"
      "    if(!both && !pTracker->mImRight.empty()){\n"
      "        pTracker->mImRight.copyTo(mImRight);\n"
      "        mvuRightDraw = pTracker->mCurrentFrame.mvuRight;\n"
      "    }\n")
patch(orb + "/src/FrameDrawer.cc",
      "cv::Mat FrameDrawer::DrawRightFrame(float imageScale)\n",
      "cv::Mat FrameDrawer::DrawStereoRight(float imageScale)\n"
      "{\n"
      "    cv::Mat im;\n"
      "    vector<cv::KeyPoint> vKeys;\n"
      "    vector<float> vuRight;\n"
      "    {\n"
      "        unique_lock<mutex> lock(mMutex);\n"
      "        if(mImRight.empty() || mvuRightDraw.empty())   // solo en estereo (en monocular mImRight es una imagen negra)\n"
      "            return im;\n"
      "        mImRight.copyTo(im);\n"
      "        vKeys = mvCurrentKeys;\n"
      "        vuRight = mvuRightDraw;\n"
      "    }\n"
      "    if(im.channels() < 3)\n"
      "        cvtColor(im, im, cv::COLOR_GRAY2BGR);\n"
      "    if(imageScale != 1.f)\n"
      "        cv::resize(im, im, cv::Size(im.cols / imageScale, im.rows / imageScale));\n"
      "    // Cada punto de la izquierda con pareja en la derecha se dibuja en su columna uR\n"
      "    for(size_t i = 0; i < vKeys.size() && i < vuRight.size(); i++)\n"
      "    {\n"
      "        if(vuRight[i] < 0)\n"
      "            continue;\n"
      "        cv::Point2f pt(vuRight[i] / imageScale, vKeys[i].pt.y / imageScale);\n"
      "        cv::circle(im, pt, 2, cv::Scalar(0, 255, 0), -1);\n"
      "    }\n"
      "    return im;\n"
      "}\n\n"
      "cv::Mat FrameDrawer::DrawRightFrame(float imageScale)\n")
patch(orb + "/src/Viewer.cc",
      "        else{\n            toShow = im;\n        }\n",
      "        else{\n"
      "            toShow = im;\n"
      "            cv::Mat imRight = mpFrameDrawer->DrawStereoRight(trackedImageScale);\n"
      "            if(!imRight.empty()){\n"
      "                // La imagen izquierda lleva debajo la barra de texto. Si las imagenes son muy anchas (KITTI)\n"
      "                // van una encima de otra con la barra al final, si no van lado a lado\n"
      "                cv::Mat imLeft = im.rowRange(0, imRight.rows), bar = im.rowRange(imRight.rows, im.rows);\n"
      "                if(imRight.cols > 2 * imRight.rows){\n"
      "                    cv::vconcat(std::vector<cv::Mat>{imLeft, imRight, bar}, toShow);\n"
      "                }\n"
      "                else{\n"
      "                    cv::copyMakeBorder(imRight, imRight, 0, bar.rows, 0, 0, cv::BORDER_CONSTANT, cv::Scalar(0, 0, 0));\n"
      "                    cv::hconcat(im, imRight, toShow);\n"
      "                }\n"
      "            }\n"
      "        }\n")
PY
fi

# 4. Compilar ORB-SLAM3 y sus librerias de terceros (DBoW2 y g2o)
if [ ! -f "$ORB/lib/libORB_SLAM3.so" ]; then
    echo "Compilando DBoW2..."
    mkdir -p "$ORB/Thirdparty/DBoW2/build" && cd "$ORB/Thirdparty/DBoW2/build"
    cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$TOOLS/env" -DCMAKE_CXX_FLAGS="-idirafter $TOOLS/env/include"
    nice make -j"$JOBS"

    echo "Compilando g2o..."
    mkdir -p "$ORB/Thirdparty/g2o/build" && cd "$ORB/Thirdparty/g2o/build"
    cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$TOOLS/env"
    nice make -j"$JOBS"

    echo "Compilando ORB-SLAM3..."
    mkdir -p "$ORB/build" && cd "$ORB/build"
    cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$TOOLS/pangolin;$TOOLS/env" \
        -DCMAKE_CXX_FLAGS="-idirafter $TOOLS/env/include" \
        -DCMAKE_SHARED_LINKER_FLAGS="-L$TOOLS/env/lib -Wl,-rpath,$TOOLS/env/lib:$TOOLS/pangolin/lib"
    nice make -j"$JOBS"
    cd "$TOOLS/.."
else
    echo "ORB-SLAM3 ya compilado en $ORB/lib"
fi

# 5. Vocabulario de ORB (DBoW2), lo carga ORB-SLAM3 al arrancar
if [ ! -f "$ORB/Vocabulary/ORBvoc.txt" ]; then
    echo "Descomprimiendo el vocabulario..."
    tar -xzf "$ORB/Vocabulary/ORBvoc.txt.tar.gz" -C "$ORB/Vocabulary"
fi

# 6. Secuencias de ejemplo (unos 680 MB). Solo si no estan ya en data
DATA="$TOOLS/../../data"
if [ ! -f "$DATA/kitti_07_mono/video.mp4" ]; then
    echo "Descargando las secuencias de ejemplo..."
    mkdir -p "$DATA"
    download "https://github.com/jilker/mcv-UHU/releases/download/clase12/datos_clase12.zip" "$DATA/datos_clase12.zip"
    python3 -m zipfile -e "$DATA/datos_clase12.zip" "$DATA"
    rm "$DATA/datos_clase12.zip"
else
    echo "Secuencias ya descargadas en $DATA"
fi

echo "ORB-SLAM3 listo en $ORB"
