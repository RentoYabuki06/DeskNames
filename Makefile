DEVELOPER := $(shell xcode-select -p)
FRAMEWORKS := $(DEVELOPER)/Library/Developer/Frameworks

.PHONY: test

test:
ifneq (,$(wildcard $(FRAMEWORKS)/Testing.framework))
	swift test --disable-xctest -Xswiftc -F$(FRAMEWORKS) \
		-Xlinker -rpath -Xlinker $(FRAMEWORKS) \
		-Xlinker -rpath -Xlinker $(DEVELOPER)/Library/Developer/usr/lib
else
	swift test
endif
