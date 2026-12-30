APP         := build/MonacaIME.app
INSTALL_DIR := $(HOME)/Library/Input Methods
INSTALLED   := $(INSTALL_DIR)/MonacaIME.app
SWIFT_FLAGS ?=
AZOOKEY     := .build/checkouts/AzooKeyKanaKanjiConverter
DICTIONARY  := $(AZOOKEY)/Sources/KanaKanjiConverterModuleWithDefaultDictionary/azooKey_dictionary_storage

# Zenzai が使う zenz のモデル。リビジョンとハッシュを固定する。
MODEL       := Models/zenz-v3.2-small-Q5_K_M.gguf
MODEL_URL   := https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf/resolve/ef3e66e3665fe6a19598e6578e9b88a994b647fd/ggml-model-Q5_K_M.gguf
MODEL_SHA   := 29c223d4c23327b80fd13ebb5ab2555057a46317997d5da391584ffbef0db673

.PHONY: build test install run uninstall clean

build: $(MODEL)
	swift build -c release --product MonacaIME $(SWIFT_FLAGS)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources $(APP)/Contents/Frameworks
	bin="$$(swift build -c release --show-bin-path $(SWIFT_FLAGS))" && \
		cp "$$bin/MonacaIME" $(APP)/Contents/MacOS/ && \
		cp -R "$$bin/llama.framework" $(APP)/Contents/Frameworks/
	cp Resources/Info.plist $(APP)/Contents/
	cp Resources/MenuIcon.tiff $(APP)/Contents/Resources/
	cp -R Resources/ja.lproj Resources/en.lproj $(APP)/Contents/Resources/
	cp -R $(DICTIONARY)/Dictionary $(APP)/Contents/Resources/
	cp $(MODEL) $(APP)/Contents/Resources/zenz.gguf
	cp $(AZOOKEY)/LICENSE $(APP)/Contents/Resources/LICENSE-AzooKeyKanaKanjiConverter
	cp $(DICTIONARY)/LICENSE $(APP)/Contents/Resources/LICENSE-azooKey_dictionary_storage
	test -d $(APP)/Contents/Resources/Dictionary/louds
	codesign --force --sign - $(APP)/Contents/Frameworks/llama.framework
	codesign --force --sign - $(APP)
	codesign --verify --strict --deep $(APP)

$(MODEL):
	mkdir -p $(@D)
	curl -fL --retry 3 -o $@.part $(MODEL_URL)
	echo "$(MODEL_SHA)  $@.part" | shasum -a 256 -c -
	mv $@.part $@

test: $(MODEL)
	swift test $(SWIFT_FLAGS)

# アプリが一瞬でも消えると入力メニューから外れることがあるため、削除せずに中身を差し替える。
install: build
	mkdir -p "$(INSTALLED)"
	/usr/bin/rsync -a --delete $(APP)/ "$(INSTALLED)/"
	codesign --verify --strict --deep "$(INSTALLED)"
	-pkill -x MonacaIME
	"$(INSTALLED)/Contents/MacOS/MonacaIME" --enable-input-source
	open "$(INSTALLED)"

# 入力メニューは前の内容を表示し続けることがあるので、起動し直させる。
run: install
	-killall TextInputMenuAgent

uninstall:
	-pkill -x MonacaIME
	rm -rf "$(INSTALLED)"

clean:
	rm -rf .build build
