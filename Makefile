APP := DeskNames.app/Contents
DEVELOPER := $(shell xcode-select -p)
FRAMEWORKS := $(DEVELOPER)/Library/Developer/Frameworks

.PHONY: app run test

app: .build/AppIcon.icns
	swift build -c release
	mkdir -p $(APP)/MacOS $(APP)/Resources
	cp .build/release/DeskNames $(APP)/MacOS/
	cp Resources/Info.plist $(APP)/
	cp .build/AppIcon.icns $(APP)/Resources/
	codesign --force --sign - DeskNames.app
	codesign --verify --strict DeskNames.app

.build/AppIcon.icns: Scripts/Icon.swift
	mkdir -p .build/AppIcon.iconset
	swift Scripts/Icon.swift
	iconutil -c icns .build/AppIcon.iconset -o $@

run: app
	open DeskNames.app

test:
ifneq (,$(wildcard $(FRAMEWORKS)/Testing.framework))
	swift test --disable-xctest -Xswiftc -F$(FRAMEWORKS) \
		-Xlinker -rpath -Xlinker $(FRAMEWORKS) \
		-Xlinker -rpath -Xlinker $(DEVELOPER)/Library/Developer/usr/lib
else
	swift test
endif
