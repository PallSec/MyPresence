# MyPresence native bridge.
#
# Jika AAR Discord Social SDK (android/app/libs/discord_partner_sdk.aar)
# ada, prefab-nya menyediakan discordpp.h dan libdiscord_partner_sdk.so,
# dan bridge mengompilasi jalur FULL memakai discordpp::Client.
# Jika tidak ada, bridge mengompilasi stub yang mengimplementasikan JNI
# yang sama tetapi selalu melaporkan sdkAvailable=false — build PREVIEW
# tetap berhasil dan tidak berpura-pura terhubung ke Discord.
cmake_minimum_required(VERSION 3.22.1)
project("mypresence_discord")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(discord_partner_sdk QUIET CONFIG)

if(discord_partner_sdk_FOUND)
    add_compile_definitions(MY_PRESENCE_HAS_SDK=1)
    message(STATUS "MyPresence: Discord Social SDK ditemukan, build FULL")
else()
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../../../libs/discord_partner_sdk.aar")
        message(FATAL_ERROR "AAR ada tetapi SDK tidak ditemukan CMake (cek prefab)")
    endif()
    add_compile_definitions(MY_PRESENCE_HAS_SDK=0)
    message(STATUS "MyPresence: Discord Social SDK tidak ditemukan, build PREVIEW (stub)")
endif()

add_library(mypresence_discord SHARED discord_bridge.cpp)

find_library(log-lib log)
find_library(android-lib android)

target_link_libraries(mypresence_discord
    ${log-lib}
    ${android-lib}
)

if(discord_partner_sdk_FOUND)
    target_link_libraries(mypresence_discord discord_partner_sdk::discord_partner_sdk)
endif()
