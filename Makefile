APP         := build/MonacaIME.app
INSTALL_DIR := $(HOME)/Library/Input Methods
INSTALLED   := $(INSTALL_DIR)/MonacaIME.app
SWIFT_FLAGS ?=
AZOOKEY     := .build/checkouts/AzooKeyKanaKanjiConverter
DICTIONARY  := $(AZOOKEY)/Sources/KanaKanjiConverterModuleWithDefaultDictionary/azooKey_dictionary_storage

.PHONY: build test install uninstall clean

build:
	swift build -c release --product MonacaIME $(SWIFT_FLAGS)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp "$$(swift build -c release --show-bin-path $(SWIFT_FLAGS))/MonacaIME" $(APP)/Contents/MacOS/
	cp Resources/Info.plist $(APP)/Contents/
	cp Resources/MenuIcon.tiff $(APP)/Contents/Resources/
	cp -R Resources/ja.lproj Resources/en.lproj $(APP)/Contents/Resources/
	cp -R $(DICTIONARY)/Dictionary $(APP)/Contents/Resources/
	cp $(AZOOKEY)/LICENSE $(APP)/Contents/Resources/LICENSE-AzooKeyKanaKanjiConverter
	cp $(DICTIONARY)/LICENSE $(APP)/Contents/Resources/LICENSE-azooKey_dictionary_storage
	test -d $(APP)/Contents/Resources/Dictionary/louds
	codesign --force --sign - $(APP)
	codesign --verify --strict $(APP)

test:
	swift test $(SWIFT_FLAGS)

install: build
	mkdir -p "$(INSTALL_DIR)"
	-pkill -x MonacaIME
	rm -rf "$(INSTALLED)"
	cp -R $(APP) "$(INSTALLED)"
	open "$(INSTALLED)"

uninstall:
	-pkill -x MonacaIME
	rm -rf "$(INSTALLED)"

clean:
	rm -rf .build build
