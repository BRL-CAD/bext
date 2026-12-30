// Exercise the installed C++17 interface on a closed box.
#include <metriko/lib.h>

int main()
{
    metriko::MatXd vertices(8, 3);
    vertices << 0,0,0, 2,0,0, 2,1,0, 0,1,0, 0,0,1, 2,0,1, 2,1,1, 0,1,1;
    metriko::MatXi faces(12, 3);
    faces << 0,2,1, 0,3,2, 4,5,6, 4,6,7, 0,1,5, 0,5,4,
             1,2,6, 1,6,5, 2,3,7, 2,7,6, 3,0,4, 3,4,7;
    constexpr double grid_scale = 0.05;
    const auto result = metriko::compute_quadrangulation(vertices, faces, grid_scale);
    if (!result || !result->pos.allFinite() || result->idx.cols() != 4 ||
        result->idx.rows() == 0 || result->idx.minCoeff() < 0 ||
        result->idx.maxCoeff() >= result->pos.rows())
        return 1;
    const auto invalid = metriko::compute_quadrangulation(vertices, faces, 0.0);
    if (invalid || invalid.error().empty())
        return 1;
    return 0;
}
