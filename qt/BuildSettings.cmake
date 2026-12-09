set(QT_BUNDLED_VERSION "6.12.0")
string(REGEX MATCH "^[0-9]+[.][0-9]+" QT_BUNDLED_SERIES
  "${QT_BUNDLED_VERSION}")
set(QT_ADDITIONAL_MODULES "" CACHE STRING
  "Additional Qt modules to clone and build in dependency order")
set(QT_ADDITIONAL_MODULE_DEPENDENCIES "" CACHE STRING
  "bext dependencies required by additional Qt modules")

list(REMOVE_DUPLICATES QT_ADDITIONAL_MODULES)
foreach(qt_module IN LISTS QT_ADDITIONAL_MODULES)
  if(NOT qt_module MATCHES "^qt[a-z0-9]+$")
    message(FATAL_ERROR
      "QT_ADDITIONAL_MODULES entry must be a Qt repository name: ${qt_module}")
  endif()
  if(qt_module STREQUAL "qtbase" OR qt_module STREQUAL "qtsvg")
    message(FATAL_ERROR
      "${qt_module} is already managed by the base Qt package")
  endif()
endforeach()
