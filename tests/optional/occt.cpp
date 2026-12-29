#include <BRep_Builder.hxx>
#include <BRepGProp.hxx>
#include <BRepPrimAPI_MakeBox.hxx>
#include <BRepTools.hxx>
#include <GProp_GProps.hxx>
#include <Standard_Failure.hxx>
#include <TopoDS_Shape.hxx>

#include <cmath>
#include <cstdlib>
#include <iostream>
#include <sstream>

int main() {
    constexpr double width = 1.0;
    constexpr double height = 2.0;
    constexpr double depth = 3.0;
    constexpr double tolerance = 1e-9;
    try {
        const TopoDS_Shape box = BRepPrimAPI_MakeBox(width, height, depth).Shape();
        std::stringstream serialized;
        BRepTools::Write(box, serialized);
        if (!serialized || serialized.str().empty()) {
            std::cerr << "OCCT produced no serialized shape\n";
            return EXIT_FAILURE;
        }
        serialized.seekg(0);
        BRep_Builder builder;
        TopoDS_Shape restored;
        BRepTools::Read(restored, serialized, builder);
        if (restored.IsNull()) {
            std::cerr << "OCCT failed to read its serialized shape\n";
            return EXIT_FAILURE;
        }
        GProp_GProps properties;
        BRepGProp::VolumeProperties(restored, properties);
        const double volume = properties.Mass();
        if (!std::isfinite(volume) || std::abs(volume - width * height * depth) > tolerance) {
            std::cerr << "Unexpected restored volume: " << volume << '\n';
            return EXIT_FAILURE;
        }
        std::cout << "OCCT solid construction and BRep roundtrip passed\n";
        return EXIT_SUCCESS;
    } catch (const Standard_Failure& error) {
        std::cerr << error.GetMessageString() << '\n';
        return EXIT_FAILURE;
    }
}
