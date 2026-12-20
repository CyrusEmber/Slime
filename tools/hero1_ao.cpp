// Offline visibility in metres, linked against the same Embree as the editor.
#include <embree4/rtcore.h>
#include <cmath>
#include <cstdint>
#include <vector>

struct Point {
    float x, y, z;
};

extern "C" __declspec(dllexport) int visibility(
        const Point *vertices, const Point *normals, int count,
        const uint32_t *indices, int faces, float radius, float bias,
        int samples, float *result) {
    RTCDevice device = rtcNewDevice(nullptr);
    if (!device) return -1;
    RTCScene scene = rtcNewScene(device);
    RTCGeometry geometry = rtcNewGeometry(device, RTC_GEOMETRY_TYPE_TRIANGLE);
    rtcSetSharedGeometryBuffer(geometry, RTC_BUFFER_TYPE_VERTEX, 0, RTC_FORMAT_FLOAT3,
                               vertices, 0, sizeof(Point), count);
    rtcSetSharedGeometryBuffer(geometry, RTC_BUFFER_TYPE_INDEX, 0, RTC_FORMAT_UINT3,
                               indices, 0, 12, faces);
    rtcCommitGeometry(geometry);
    rtcAttachGeometry(scene, geometry);
    rtcReleaseGeometry(geometry);
    rtcCommitScene(scene);
    // A common spherical lattice keeps adjacent duplicated vertices coherent.
    std::vector<Point> sphere;
    for (int i = 0; i < samples * 2; ++i) {
        double z = (i + 0.5) / samples - 1.0;
        double r = std::sqrt(1.0 - z * z), a = i * 2.399963229728653;
        sphere.push_back({float(r * std::cos(a)), float(r * std::sin(a)), float(z)});
    }
    #pragma omp parallel for schedule(dynamic, 512)
    for (int i = 0; i < count; ++i) {
        Point p = vertices[i], n = normals[i];
        float blocked = 0, total = 0;
        for (const auto &d : sphere) {
            float cosine = n.x*d.x + n.y*d.y + n.z*d.z;
            if (cosine <= 0) continue;
            total += cosine;
            RTCRayHit hit{};
            hit.ray = {p.x + bias*n.x, p.y + bias*n.y, p.z + bias*n.z, bias,
                       d.x, d.y, d.z, 0, radius, 0xffffffffu, 0, 0};
            hit.hit.geomID = RTC_INVALID_GEOMETRY_ID;
            rtcIntersect1(scene, &hit);
            if (hit.hit.geomID != RTC_INVALID_GEOMETRY_ID) {
                float x = hit.ray.tfar / radius;
                blocked += cosine * (1.0f - x*x*(3.0f - 2.0f*x));
            }
        }
        result[i] = total > 0 ? 1.0f - blocked / total : 1.0f;
    }
    auto error = rtcGetDeviceError(device);
    rtcReleaseScene(scene);
    rtcReleaseDevice(device);
    return int(error);
}
