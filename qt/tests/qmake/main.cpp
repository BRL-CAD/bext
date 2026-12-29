#include <QtCore/QByteArray>
#include <QtCore/QString>
#include <QtWidgets/QApplication>
#include <QtWidgets/QWidget>
#include <cstdlib>
#include <cstdio>

#ifdef _WIN32
#include <QtNetwork/QSslSocket>

namespace {
bool check_windows_tls() {
    if (!QSslSocket::supportsSsl() || QSslSocket::activeBackend() != QStringLiteral("schannel")) {
        std::fprintf(stderr, "Qt Windows TLS backend is unavailable\n");
        return false;
    }
    return true;
}
}
#endif

#if defined(BEXT_EXPECT_INTEL) && !defined(__INTEL_LLVM_COMPILER)
#error The Intel qmake specification selected another compiler
#endif
#if defined(BEXT_EXPECT_MSVC) && (!defined(_MSC_VER) || defined(__clang__))
#error The MSVC qmake specification selected another compiler
#endif
#if defined(BEXT_EXPECT_GNU) && (!defined(__GNUC__) || defined(__clang__))
#error The MinGW qmake specification selected another compiler
#endif

int main(int argc, char* argv[]) {
    QApplication application(argc, argv);
    const auto text = QString::fromUtf8("Qt bootstrap \xCE\xBB");
    QWidget widget;
    widget.setWindowTitle(text);
    if (!widget.winId()) return EXIT_FAILURE;
#ifdef _WIN32
    if (!check_windows_tls()) return EXIT_FAILURE;
#endif
    const auto bytes = text.toUtf8();
    return qUncompress(qCompress(bytes)) == bytes ? EXIT_SUCCESS : EXIT_FAILURE;
}
