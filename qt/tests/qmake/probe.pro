QT = core widgets
win32: QT += network
CONFIG += console c++17
CONFIG -= app_bundle debug_and_release
TARGET = qmake_probe
SOURCES = $$PWD/main.cpp
