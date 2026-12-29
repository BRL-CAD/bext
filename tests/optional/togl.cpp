#include <windows.h>
#include <GL/gl.h>
#include <togl/togl.h>

#include <array>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <memory>
#include <stdexcept>

namespace {
void require(bool success, const char* message) {
    if (!success) throw std::runtime_error(message);
}

void evaluate(Tcl_Interp* interpreter, const char* script) {
    if (Tcl_Eval(interpreter, script) != TCL_OK) {
        throw std::runtime_error(Tcl_GetStringResult(interpreter));
    }
}

HMODULE module_for(const void* address) {
    HMODULE module = nullptr;
    require(GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
            GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
            static_cast<LPCWSTR>(address), &module) != 0,
            "Cannot locate the Togl module");
    return module;
}

void check_contexts(Tcl_Interp* interpreter, const std::filesystem::path& prefix) {
    const auto tcl_library = (prefix / "lib/tcl8.6").u8string();
    Tcl_SetVar(interpreter, "tcl_library", tcl_library.c_str(), TCL_GLOBAL_ONLY);
    if (Tcl_Init(interpreter) != TCL_OK) {
        throw std::runtime_error(Tcl_GetStringResult(interpreter));
    }
    Tcl_SetVar(interpreter, "staged_prefix", prefix.u8string().c_str(), TCL_GLOBAL_ONLY);
    evaluate(interpreter,
        "lappend auto_path [file join $staged_prefix lib]; "
        "package require Tk; package require Togl3D; wm withdraw .; "
        "togl3d .first -width 64 -height 64 -rgba true -double true; "
        "togl3d .second -width 64 -height 64 -rgba true -double true; "
        "pack .first .second; update");
    Tcl_CmdInfo command{};
    require(Tcl_GetCommandInfo(interpreter, "togl3d", &command) != 0,
            "Togl did not register its widget command");
    require(module_for(reinterpret_cast<const void*>(command.objProc)) ==
            module_for(reinterpret_cast<const void*>(&Togl3d_FromName)),
            "Tcl and the linked C API loaded different Togl DLLs");
    Togl* first = Togl3d_FromName(interpreter, ".first");
    Togl* second = Togl3d_FromName(interpreter, ".second");
    require(first && second, "Togl C API could not find the loaded widgets");
    require(Togl3d_MakeCurrent(first) == 0, "Cannot activate Togl context");
    const auto version = glGetString(GL_VERSION);
    require(version != nullptr, "No active OpenGL context");
    std::cout << "OpenGL " << version << '\n';
    int width = 0, height = 0;
    require(Togl3d_FramebufferSize(first, &width, &height) == 0 && width > 0 && height > 0,
            "Invalid Togl framebuffer size");
    require(Togl3d_TkWindow(first) != nullptr && Togl3d_PixelScale(first) > 0,
            "Missing Togl native window or pixel scale");
    glViewport(0, 0, width, height);
    glClearColor(0.0f, 1.0f, 0.0f, 1.0f);
    glClear(GL_COLOR_BUFFER_BIT);
    glReadBuffer(GL_BACK);
    glPixelStorei(GL_PACK_ALIGNMENT, 1);
    std::array<unsigned char, 3> pixel{};
    constexpr std::array<unsigned char, 3> expected_pixel{0, 255, 0};
    glReadPixels(0, 0, 1, 1, GL_RGB, GL_UNSIGNED_BYTE, pixel.data());
    require(glGetError() == GL_NO_ERROR && pixel == expected_pixel,
            "Togl framebuffer rendering/readback failed");
    require(Togl3d_SwapBuffers(first) == 0, "Togl buffer swap failed");
    const GLuint list = glGenLists(1);
    require(list != 0, "Cannot allocate an OpenGL display list");
    glNewList(list, GL_COMPILE);
    glColor3f(1.0f, 0.0f, 0.0f);
    glEndList();
    require(glIsList(list) == GL_TRUE, "Display list was not created");
    require(Togl3d_ShareLists(second, first) == 0, "Cannot share Togl display lists");
    require(Togl3d_MakeCurrent(second) == 0 && glIsList(list) == GL_TRUE,
            "Shared display list is not visible");
    require(Togl3d_ShareLists(second, nullptr) == 0, "Cannot restore a private Togl context");
    require(Togl3d_MakeCurrent(second) == 0 && glIsList(list) == GL_FALSE,
            "Private context retained a shared display list");
    require(Togl3d_MakeCurrent(first) == 0 && glIsList(list) == GL_TRUE,
            "Sharing damaged the source context");
    glDeleteLists(list, 1);
    evaluate(interpreter, "destroy .");
    std::cout << "Togl package loading, drawing and context sharing passed\n";
}
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "Usage: togl_context <staged-prefix>\n";
        return EXIT_FAILURE;
    }
    Tcl_FindExecutable(argv[0]);
    int status = EXIT_FAILURE;
    {
        std::unique_ptr<Tcl_Interp, decltype(&Tcl_DeleteInterp)> interpreter(
            Tcl_CreateInterp(), &Tcl_DeleteInterp);
        try {
            require(interpreter != nullptr, "Cannot create Tcl interpreter");
            check_contexts(interpreter.get(), std::filesystem::u8path(argv[1]));
            status = EXIT_SUCCESS;
        } catch (const std::exception& error) {
            std::cerr << error.what() << '\n';
        }
    }
    Tcl_Finalize();
    return status;
}
