#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#include <cstdlib>

extern "C" int check_stack();
extern "C" void fill_stack(int* values, int count) {
    for (int index = 0; index < count; ++index) values[index] = index;
}

static DWORD WINAPI run_probe(void*) {
    constexpr int expected = 65535;
    return check_stack() == expected ? EXIT_SUCCESS : EXIT_FAILURE;
}

int main() {
    SYSTEM_INFO system{};
    GetSystemInfo(&system);
    // Commit only one page initially: the generated probe must grow the stack
    // through its guard page before the escaped array can be written safely.
    HANDLE thread = CreateThread(nullptr, system.dwPageSize, run_probe, nullptr, 0, nullptr);
    if (!thread) {
        std::fprintf(stderr, "CreateThread failed: %lu\n", GetLastError());
        return EXIT_FAILURE;
    }
    DWORD result = EXIT_FAILURE;
    const DWORD wait = WaitForSingleObject(thread, INFINITE);
    const bool succeeded = wait == WAIT_OBJECT_0 && GetExitCodeThread(thread, &result);
    CloseHandle(thread);
    return succeeded ? static_cast<int>(result) : EXIT_FAILURE;
}
