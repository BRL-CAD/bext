#include <CGAL/Exact_predicates_exact_constructions_kernel.h>
#include <kigumi/Corefine.h>

#include <iostream>
#include <iterator>
#include <vector>

int main()
{
    using Kernel = CGAL::Exact_predicates_exact_constructions_kernel;
    using Soup = kigumi::Triangle_soup<Kernel, int>;
    Soup plate, cutter;
    auto face = plate.add_face({plate.add_vertex({0, 0, 0}), plate.add_vertex({2, 0, 0}),
                                plate.add_vertex({0, 2, 0})});
    cutter.add_face({cutter.add_vertex({1, -1, -1}), cutter.add_vertex({1, 3, -1}),
                     cutter.add_vertex({1, -1, 3})});

    // The cut at x = 1 leaves a triangle and a quadrilateral on the plate.
    kigumi::Corefine split{plate, cutter, kigumi::Corefine_mode::LEFT_ONLY};
    std::vector<kigumi::Face> pieces;
    split.get_left_faces(face, std::back_inserter(pieces));
    if (pieces.size() != 3) {
        std::cerr << "Expected three plate triangles, got " << pieces.size() << '\n';
        return 1;
    }
    return 0;
}
