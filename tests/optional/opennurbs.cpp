#include <string>
#include <opennurbs.h>

// Every disconnected rectangular face contributes one loop and four
// vertices, edges and trims. Tag the objects before making interior holes.
template<class Array>
static bool tag(Array &objects, int stride)
{
    for (int i = 0; i < objects.Count(); ++i) {
        if (!objects[i].SetUserString(L"source", std::to_wstring(i / stride).c_str()))
            return false;
    }
    return true;
}

template<class Array>
static bool survivors(const Array &objects, int stride, int count)
{
    if (objects.Count() != count * stride)
        return false;
    for (int i = 0; i < objects.Count(); ++i) {
        const auto &item = objects[i];
        const auto *data = item.FirstUserData();
        ON_wString id;
        if (!data || data->Owner() != &item || !item.GetUserString(L"source", id))
            return false;
        if (std::to_wstring(2 * (i / stride) + 1) != id.Array())
            return false;
    }
    return true;
}

int main()
{
    ON::Begin();
    ON_Brep b;
    constexpr int pairs = 4;
    constexpr int sides = 4;
    for (int i = 0; i < 2 * pairs; ++i) {
        ON_PlaneSurface plane(ON_Plane::World_xy);
        plane.SetExtents(0, ON_Interval(2 * i, 2 * i + 1), true);
        plane.SetExtents(1, ON_Interval(0, 1), true);
        if (!b.NewFace(plane))
            return 1;
    }
    const int expected = 2 * pairs * sides;
    if (b.m_E.Count() != expected || b.m_V.Count() != expected || b.m_T.Count() != expected)
        return 1;
    b.SetTolerancesBoxesAndFlags();
    // OpenNURBS leaves these unset. The unit squares are exact.
    for (int i = 0; i < b.m_E.Count(); ++i) {
        b.m_E[i].m_tolerance = 0;
        b.m_V[i].m_tolerance = 0;
        b.m_T[i].m_tolerance[0] = b.m_T[i].m_tolerance[1] = 0;
    }
    ON_TextLog log;
    if (!b.IsValid(&log) || !tag(b.m_F, 1) || !tag(b.m_L, 1) ||
        !tag(b.m_E, sides) || !tag(b.m_V, sides) || !tag(b.m_T, sides))
        return 2;
    for (int i = 0; i < b.m_F.Count(); i += 2)
        b.DeleteFace(b.m_F[i], true);
    if (!b.Compact() || !b.IsValid(&log) || b.m_S.Count() != pairs ||
        b.m_C2.Count() != pairs * sides || b.m_C3.Count() != pairs * sides)
        return 3;
    if (!survivors(b.m_F, 1, pairs) || !survivors(b.m_L, 1, pairs) ||
        !survivors(b.m_E, sides, pairs) || !survivors(b.m_V, sides, pairs) ||
        !survivors(b.m_T, sides, pairs))
        return 4;
    return 0;
}
