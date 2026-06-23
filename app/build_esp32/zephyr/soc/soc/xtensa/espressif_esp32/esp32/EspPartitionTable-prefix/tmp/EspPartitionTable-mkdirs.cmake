# Distributed under the OSI-approved BSD 3-Clause License.  See accompanying
# file LICENSE.rst or https://cmake.org/licensing for details.

cmake_minimum_required(VERSION ${CMAKE_VERSION}) # this file comes with cmake

# If CMAKE_DISABLE_SOURCE_CHANGES is set to true and the source directory is an
# existing directory in our source tree, calling file(MAKE_DIRECTORY) on it
# would cause a fatal error, even though it would be a no-op.
if(NOT EXISTS "C:/Users/wael/zephyr-codespace/deps/modules/hal/espressif/components/partition_table")
  file(MAKE_DIRECTORY "C:/Users/wael/zephyr-codespace/deps/modules/hal/espressif/components/partition_table")
endif()
file(MAKE_DIRECTORY
  "C:/Users/wael/zephyr-codespace/app/build_esp32/esp-idf/build"
  "C:/Users/wael/zephyr-codespace/app/build_esp32/zephyr/soc/soc/xtensa/espressif_esp32/esp32/EspPartitionTable-prefix"
  "C:/Users/wael/zephyr-codespace/app/build_esp32/zephyr/soc/soc/xtensa/espressif_esp32/esp32/EspPartitionTable-prefix/tmp"
  "C:/Users/wael/zephyr-codespace/app/build_esp32/zephyr/soc/soc/xtensa/espressif_esp32/esp32/EspPartitionTable-prefix/src/EspPartitionTable-stamp"
  "C:/Users/wael/zephyr-codespace/app/build_esp32/zephyr/soc/soc/xtensa/espressif_esp32/esp32/EspPartitionTable-prefix/src"
  "C:/Users/wael/zephyr-codespace/app/build_esp32/zephyr/soc/soc/xtensa/espressif_esp32/esp32/EspPartitionTable-prefix/src/EspPartitionTable-stamp"
)

set(configSubDirs )
foreach(subDir IN LISTS configSubDirs)
    file(MAKE_DIRECTORY "C:/Users/wael/zephyr-codespace/app/build_esp32/zephyr/soc/soc/xtensa/espressif_esp32/esp32/EspPartitionTable-prefix/src/EspPartitionTable-stamp/${subDir}")
endforeach()
if(cfgdir)
  file(MAKE_DIRECTORY "C:/Users/wael/zephyr-codespace/app/build_esp32/zephyr/soc/soc/xtensa/espressif_esp32/esp32/EspPartitionTable-prefix/src/EspPartitionTable-stamp${cfgdir}") # cfgdir has leading slash
endif()
