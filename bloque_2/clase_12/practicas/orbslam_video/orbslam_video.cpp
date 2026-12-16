// ORB-SLAM3 a partir de una carpeta con un video y su fichero de calibracion, en modo monocular o estereo.
// La carpeta tiene que tener calibration.yml y un video (mp4, avi, mov o mkv). El modo sale de la calibracion:
//   monocular: calibration.yml de la clase 7 (cameraMatrix y distCoeffs)
//   estereo:   calibration.yml de la clase 9 (cameraMatrixL, distCoeffsL, cameraMatrixR, distCoeffsR, R y T
//              con X_R = R X_L + T) y un video con la imagen izquierda y la derecha una al lado de la otra
// El video tiene que estar grabado con las mismas camaras y la misma resolucion que la calibracion.
//
// Uso: ./orbslam_video carpeta [num_features]
//   num_features: puntos ORB por imagen. Por defecto 1000, o 2000 si la imagen pasa de 1000 pixels de ancho
//   Al acabar el video el visor sigue abierto para mirar el mapa. Se sale con el boton Stop del visor o con [ESC]
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <thread>

#include <opencv2/core.hpp>
#include <opencv2/videoio.hpp>

#include <System.h>

// Parametros de una camara (Camera1 o Camera2) en el fichero de configuracion de ORB-SLAM3
void writeCamera(std::ofstream &out, const std::string &name, cv::Mat K, const cv::Mat &dist)
{
    K.convertTo(K, CV_64F);
    std::vector<double> d(5, 0.0);                      // k1 k2 p1 p2 k3
    cv::Mat dd;
    dist.convertTo(dd, CV_64F);
    for (int i = 0; i < std::min<int>(5, dd.total()); i++)
        d[i] = dd.reshape(1, 1).at<double>(i);
    out << name << ".fx: " << K.at<double>(0, 0) << "\n" << name << ".fy: " << K.at<double>(1, 1) << "\n"
        << name << ".cx: " << K.at<double>(0, 2) << "\n" << name << ".cy: " << K.at<double>(1, 2) << "\n"
        << name << ".k1: " << d[0] << "\n" << name << ".k2: " << d[1] << "\n"
        << name << ".p1: " << d[2] << "\n" << name << ".p2: " << d[3] << "\n" << name << ".k3: " << d[4] << "\n";
}

int main(int argc, char *argv[])
{
    if (argc != 2 && argc != 3) {
        std::cerr << "Usage: ./orbslam_video folder [num_features]" << std::endl;
        return -1;
    }

    // 0. Ficheros de la carpeta: calibration.yml y el primer video que haya
    const std::filesystem::path folder = argv[1];
    const std::string calibPath = (folder / "calibration.yml").string();
    std::string videoPath;
    if (std::filesystem::is_directory(folder)) {
        std::vector<std::filesystem::path> files(std::filesystem::directory_iterator(folder), {});
        std::sort(files.begin(), files.end());
        for (const auto &f : files) {
            std::string ext = f.extension().string();
            std::transform(ext.begin(), ext.end(), ext.begin(), ::tolower);
            if (ext == ".mp4" || ext == ".avi" || ext == ".mov" || ext == ".mkv") {
                videoPath = f.string();
                break;
            }
        }
    }
    if (videoPath.empty()) {
        std::cerr << "No video (mp4, avi, mov or mkv) found in " << folder.string() << std::endl;
        return -1;
    }

    // 1. Calibracion: monocular (clase 7) o estereo (clase 9)
    cv::FileStorage fs(calibPath, cv::FileStorage::READ);
    if (!fs.isOpened()) {
        std::cerr << "Cannot read " << calibPath << std::endl;
        return -1;
    }
    const bool stereo = !fs["cameraMatrixL"].empty();
    cv::Mat K, dist, KR, distR, R, T;
    if (stereo) {
        fs["cameraMatrixL"] >> K;
        fs["distCoeffsL"] >> dist;
        fs["cameraMatrixR"] >> KR;
        fs["distCoeffsR"] >> distR;
        fs["R"] >> R;
        fs["T"] >> T;
    } else {
        fs["cameraMatrix"] >> K;
        fs["distCoeffs"] >> dist;
    }
    if (K.empty() || (stereo && (KR.empty() || R.empty() || T.empty()))) {
        std::cerr << "Incomplete calibration in " << calibPath << std::endl;
        return -1;
    }

    // 2. Video (en estereo, cada fotograma lleva la imagen izquierda y la derecha una al lado de la otra)
    cv::VideoCapture video(videoPath);
    if (!video.isOpened()) {
        std::cerr << "Cannot open " << videoPath << std::endl;
        return -1;
    }
    const int width = video.get(cv::CAP_PROP_FRAME_WIDTH) / (stereo ? 2 : 1);
    const int height = video.get(cv::CAP_PROP_FRAME_HEIGHT);
    double fps = video.get(cv::CAP_PROP_FPS);
    if (fps <= 0)
        fps = 30;
    const int features = argc == 3 ? std::atoi(argv[2]) : (width > 1000 ? 2000 : 1000);
    std::cout << (stereo ? "Stereo" : "Monocular") << ", images " << width << "x" << height << " at " << fps
              << " fps, " << features << " ORB features" << std::endl;
    if (K.at<double>(0, 2) > width || K.at<double>(1, 2) > height)
        std::cerr << "WARNING: the principal point is outside the image. Was the calibration done at this "
                  << "resolution?" << std::endl;

    // 3. Fichero de configuracion de ORB-SLAM3 (se genera a partir de la calibracion)
    const auto tmp = std::filesystem::temp_directory_path();
    const std::string settings = (tmp / "slam_video_settings.yaml").string();
    std::ofstream out(settings);
    out << std::showpoint;                              // reales siempre con punto (ORB-SLAM3 rechaza "0")
    out << "%YAML:1.0\n" << "File.version: \"1.0\"\n" << "Camera.type: \"PinHole\"\n";
    writeCamera(out, "Camera1", K, dist);
    if (stereo) {
        // ORB-SLAM3 pide la pose de la camara derecha en la izquierda: X_L = R^T X_R - R^T T
        cv::Mat R64, T64;
        R.convertTo(R64, CV_64F);
        T.convertTo(T64, CV_64F);
        cv::Mat Rt = R64.t(), t = -Rt * T64.reshape(1, 3);
        writeCamera(out, "Camera2", KR, distR);
        out << "Stereo.ThDepth: 40.0\n" << "Stereo.T_c1_c2: !!opencv-matrix\n  rows: 4\n  cols: 4\n  dt: f\n  data: [";
        for (int r = 0; r < 3; r++)
            out << Rt.at<double>(r, 0) << ", " << Rt.at<double>(r, 1) << ", " << Rt.at<double>(r, 2) << ", "
                << t.at<double>(r) << ", ";
        out << "0.0, 0.0, 0.0, 1.0]\n";
    }
    out << "Camera.width: " << width << "\n"
        << "Camera.height: " << height << "\n"
        << "Camera.fps: " << std::lround(fps) << "\n"
        << "Camera.RGB: 0\n"                            // OpenCV da las imagenes en BGR
        << "ORBextractor.nFeatures: " << features << "\n"
        << "ORBextractor.scaleFactor: 1.2\n"
        << "ORBextractor.nLevels: 8\n"
        << "ORBextractor.iniThFAST: 20\n"
        << "ORBextractor.minThFAST: 7\n"
        << "Viewer.KeyFrameSize: 0.05\n"
        << "Viewer.KeyFrameLineWidth: 1.0\n"
        << "Viewer.GraphLineWidth: 0.9\n"
        << "Viewer.PointSize: 2.0\n"
        << "Viewer.CameraSize: 0.08\n"
        << "Viewer.CameraLineWidth: 3.0\n"
        << "Viewer.ViewpointX: 0.0\n"
        << "Viewer.ViewpointY: -0.7\n"
        << "Viewer.ViewpointZ: -1.8\n"
        << "Viewer.ViewpointF: 500.0\n";
    out.close();

    // 4. SLAM, a la velocidad del video. El visor usa el OpenGL por software (Mesa) descargado en orbslam3/tools.
    //    Al pulsar Stop, ORB-SLAM3 guarda la trayectoria en la carpeta actual: se cambia a la temporal
    setenv("__EGL_VENDOR_LIBRARY_DIRS", EGL_VENDOR_DIR, 1);
    std::filesystem::current_path(tmp);
    ORB_SLAM3::System slam(ORBSLAM3_VOCABULARY, settings,
                           stereo ? ORB_SLAM3::System::STEREO : ORB_SLAM3::System::MONOCULAR, true);
    cv::Mat frame;
    for (int i = 0; video.read(frame) && !slam.isShutDown(); i++) {
        auto start = std::chrono::steady_clock::now();
        if (stereo)
            slam.TrackStereo(frame.colRange(0, width).clone(), frame.colRange(width, 2 * width).clone(), i / fps);
        else
            slam.TrackMonocular(frame, i / fps);
        std::this_thread::sleep_until(start + std::chrono::duration<double>(1.0 / fps));
    }
    std::cout << "End of video. Press Stop or ESC in the viewer to quit" << std::endl;
    while (!slam.isShutDown())                          // el boton Stop del visor para el SLAM
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
    std::_Exit(0);                                      // sin destructores: el cierre de ORB-SLAM3 falla a veces
}
