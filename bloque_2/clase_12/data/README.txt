DATOS DE LA CLASE 12 (SLAM CON ORB-SLAM3)
=========================================

DESCARGAR Y COMPILAR ORB-SLAM3 Y DESCARGAR LOS DATOS (SOLO LA PRIMERA VEZ, TARDA UNOS 10-20 MINUTOS)
------
  cd /workspace/bloque_2/clase_12
  ./orbslam3/descargar_orbslam3.sh


DESCARGAR SOLO LOS DATOS (UNOS 680 MB, YA LO HACE EL SCRIPT ANTERIOR):
------
LINK DIRECTO: https://github.com/jilker/mcv-UHU/releases/download/clase12/datos_clase12.zip

  cd /workspace/bloque_2/clase_12
  python3 -c "import urllib.request; urllib.request.urlretrieve('https://github.com/jilker/mcv-UHU/releases/download/clase12/datos_clase12.zip', 'data/datos_clase12.zip')"
  python3 -m zipfile -e data/datos_clase12.zip data
  rm data/datos_clase12.zip


COMPILAR ORBSLAM_VIDEO
----------------------
  cd practicas/orbslam_video
  mkdir build && cd build
  cmake .. && make


EJECUTAR
--------
  ./orbslam_video carpeta

  # EJEMPLOS (desde practicas/orbslam_video/build)
  ./orbslam_video ../../../data/tum_fr1_xyz_mono
  ./orbslam_video ../../../data/kitti_07_mono
  ./orbslam_video ../../../data/kitti_07_stereo


SECUENCIAS
----------
  tum_fr1_xyz_mono      escritorio, movimiento suave
  tum_fr1_desk_mono     escritorio, movimiento mas rapido
  tum_fr1_room_mono     vuelta a una habitacion, loop closure
  euroc_mh01_mono       dron en una nave industrial
  euroc_mh01_stereo     dron en una nave industrial
  kitti_00_mono         coche por ciudad, trayectoria larga con varios loop closures
  kitti_05_mono         coche por ciudad, loop closures
  kitti_05_stereo       coche por ciudad, loop closures
  kitti_06_mono         coche por ciudad, loop closures
  kitti_06_stereo       coche por ciudad, loop closures
  kitti_07_mono         coche por ciudad, loop closures
  kitti_07_stereo       coche por ciudad, loop closures
  paseo_mono            paseo por la calle grabado con un movil (velocidad 3x)

  Fuentes:
  TUM RGB-D:  https://cvg.cit.tum.de/data/datasets/rgbd-dataset
  EuRoC MAV:  https://projects.asl.ethz.ch/datasets/doku.php?id=kmavvisualinertialdatasets
  KITTI:      https://www.cvlibs.net/datasets/kitti/ (secuencias raw equivalentes a las de odometria)


VIDEO PROPIO
------------
  1. Calibrar la camara con la practica de la clase 7
  2. Grabar un video con la misma camara y la misma resolucion
  3. Poner el video y calibration.yml en una carpeta, por ejemplo data/mi_video
  4. ./orbslam_video ../../../data/mi_video
