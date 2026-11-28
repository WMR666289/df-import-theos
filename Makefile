TARGET = iphone:clang:latest:14.0
ARCHS = arm64
DEBUG = 0
FINALPACKAGE = 1
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = DeltaForceImporter

DeltaForceImporter_FILES = main.m AppDelegate.m ViewController.m SandboxEscape.m
DeltaForceImporter_FRAMEWORKS = UIKit Foundation CoreFoundation
DeltaForceImporter_PRIVATE_FRAMEWORKS =
DeltaForceImporter_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
DeltaForceImporter_CODESIGN_FLAGS = -SDeltaForceImporter/DeltaForceImporter.entitlements
DeltaForceImporter_INSTALL_PATH = /Applications

include $(THEOS_MAKE_PATH)/application.mk
