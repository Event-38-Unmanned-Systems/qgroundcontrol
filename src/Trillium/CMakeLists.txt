add_library(Trillium
	TrilliumGimbal.cc
	TrilliumGimbal.h
	TrilliumOrionProtocol.h
)

target_link_libraries(Trillium
	PUBLIC
		qgc
		Qt5::Network
		Qt5::Positioning
)

target_include_directories(Trillium PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
