#include <oqmc/pmjbn.h>
#include <oqmc/sobol.h>

#include <array>
#include <cmath>
#include <cstdlib>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>

namespace {
template<class Sampler>
void check_sampler(const char* name) {
    constexpr int sample_count = 4096;
    constexpr int dimensions = 2;
    constexpr int domain_key = 37;
    constexpr int pixel_x = 7;
    constexpr int pixel_y = 11;
    constexpr int frame = 0;
    constexpr double expected_mean = 0.5;
    constexpr double mean_tolerance = 0.015;
    std::vector<char> cache(Sampler::cacheSize);
    Sampler::initialiseCache(cache.data());
    std::array<double, dimensions> sum{};
    bool distinct_domain = false;
    for (int index = 0; index < sample_count; ++index) {
        const Sampler domain(pixel_x, pixel_y, frame, index, cache.data());
        std::array<float, dimensions> point{}, repeated{}, branched{};
        domain.template drawSample<dimensions>(point.data());
        domain.template drawSample<dimensions>(repeated.data());
        domain.newDomain(domain_key).template drawSample<dimensions>(branched.data());
        if (point != repeated) throw std::runtime_error(std::string(name) + ": samples are not repeatable");
        distinct_domain = distinct_domain || point != branched;
        for (int dimension = 0; dimension < dimensions; ++dimension) {
            const auto value = point[dimension];
            if (!std::isfinite(value) || value < 0.0f || value >= 1.0f) {
                throw std::runtime_error(std::string(name) + ": sample outside [0,1)");
            }
            sum[dimension] += value;
        }
    }
    if (!distinct_domain) throw std::runtime_error(std::string(name) + ": domain branching had no effect");
    for (const auto total : sum) {
        if (std::abs(total / sample_count - expected_mean) > mean_tolerance) {
            throw std::runtime_error(std::string(name) + ": unexpected sample mean");
        }
    }
    std::cout << name << " sampling, cache and domain branching passed\n";
}
}

int main() {
    try {
        check_sampler<oqmc::SobolSampler>("Sobol");
        check_sampler<oqmc::PmjBnSampler>("PMJ blue noise");
        return EXIT_SUCCESS;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return EXIT_FAILURE;
    }
}
