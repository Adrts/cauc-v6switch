# cauc-v6switch 构建入口（设计文档 §5.6 / §7）
#
# 常用命令（Windows 下 make / mingw32-make 均可）：
#   make             # 全量：venv → 依赖 → v6core.dll → clangd 数据库 → PyInstaller 打包
#   make venv        # 仅创建虚拟环境（app/.venv，Python ≥ 3.11）
#   make deps        # 安装应用与开发依赖（app[dev]：PyYAML / pytest / PyInstaller）
#   make dll         # 仅编译 dist/v6switch/v6core.dll（增量）
#   make compile-db  # 仅生成 build/compile_commands.json（clangd）
#   make package     # 仅打包 dist/v6switch/（自动依赖 dll；不重复安装依赖）
#   make clean       # 清理 dist/、build/ 与缓存（保留 app/.venv）
#   make distclean   # clean + 删除 app/.venv
#
# 工具链可覆盖：make CXX=... （默认使用 PATH 中的 clang++；Make 内置默认值为 g++，故显式替换）

# ---------- 工具链 ----------
# GNU Make 内置 CXX/CXXFLAGS/LDFLAGS 为默认空值（origin=default）或未定义（undefined），
# 仅在用户未自定义（命令行/环境）时填入工程默认值
ifneq ($(filter $(origin CXX),default undefined),)
CXX := clang++.exe
endif
# 必备编译选项独立成变量，避免用户经环境变量覆盖 CXXFLAGS 时丢失标准/目标平台定义
CXX_BASE := -std=c++17 -D_WIN32_WINNT=0x0601
ifneq ($(filter $(origin CXXFLAGS),default undefined),)
CXXFLAGS := -O2 -Wall -Wextra
endif
ALL_CXXFLAGS := $(CXX_BASE) $(CXXFLAGS)
# 必备链接选项：posix 线程模型工具链（如 winlibs clang）需静态引入 winpthread，
# 否则 std::mutex 相关符号未定义且会引入 libwinpthread-1.dll 依赖
THREAD_FLAGS ?= -pthread
ifneq ($(filter $(origin LDFLAGS),default undefined),)
LDFLAGS := -static
endif
DLL_LIBS ?= -lipHlpApi -lws2_32 -lole32 -loleaut32 -luuid -ladvapi32

# ---------- 虚拟环境 ----------
VENV_DIR   := app/.venv
VENV_PY    := $(VENV_DIR)/Scripts/python.exe
DEPS_STAMP := $(VENV_DIR)/.deps.stamp
# 仅用于 venv 创建前置阶段（此时尚无 venv）：系统 Python 引导
BOOT_PY    ?= python

# ---------- 目录与产物 ----------
OBJ_DIR    := build/obj
COMPILE_DB := build/compile_commands.json
PYI_STAGE  := build/pyinstaller-dist
DIST_DIR   := dist/v6switch
DLL        := $(DIST_DIR)/v6core.dll
APP_EXE    := $(DIST_DIR)/v6switch.exe

# ---------- 源文件 ----------
DLL_SRC := $(wildcard v6core/src/*.cpp) $(wildcard v6core/src/util/*.cpp)
DLL_HDR := v6core/include/v6core.h $(wildcard v6core/src/*.hpp) $(wildcard v6core/src/util/*.hpp)
# 保留源码子目录结构（build/obj/api.o、build/obj/util/error.o），避免同名文件互相覆盖
DLL_OBJ := $(patsubst v6core/src/%.cpp,$(OBJ_DIR)/%.o,$(DLL_SRC))
OBJ_DIRS := $(sort $(dir $(DLL_OBJ)))

APP_SRC := $(wildcard app/v6switch/*.py) $(wildcard app/v6switch/bindings/*.py) \
           $(wildcard app/v6switch/resources/*) app/run.py app/pyproject.toml

# 输出外显：默认只显示阶段行，make V=1 打印完整命令行
V ?= 0
Q := $(if $(filter 1,$(V)),,@)

# PyInstaller 启动横幅经环境变量压制（其 --log-level 拦不住 basicConfig 层）
export PYI_LOG_LEVEL := WARN

.PHONY: all venv deps dll compile-db package clean distclean

all: deps dll compile-db package
	@echo DONE: $(DLL) $(APP_EXE) $(COMPILE_DB)

# ---------- ① 虚拟环境与依赖 ----------
venv: $(VENV_PY)

deps: $(DEPS_STAMP)

$(VENV_PY):
	@echo VENV $(VENV_DIR)
	$(Q)"$(BOOT_PY)" -m venv "$(VENV_DIR)"

# 依赖清单变化时重装；stamp 放在 venv 内，make clean 不触发重装
$(DEPS_STAMP): app/pyproject.toml | $(VENV_PY)
	@echo DEPS app[dev]
	$(Q)"$(VENV_PY)" -m pip install --disable-pip-version-check -e "app[dev]"
	@"$(VENV_PY)" -c "import pathlib,sys; pathlib.Path(sys.argv[1]).touch()" "$@"

# ---------- ② v6core.dll（增量编译） ----------
$(OBJ_DIRS): | $(VENV_PY)
	@"$(VENV_PY)" -c "import pathlib,sys; pathlib.Path(sys.argv[1]).mkdir(parents=True, exist_ok=True)" "$@"

$(OBJ_DIR)/%.o: v6core/src/%.cpp $(DLL_HDR) Makefile | $(OBJ_DIRS)
	@echo CXX $<
	$(Q)$(CXX) $(ALL_CXXFLAGS) -Iv6core/include -Iv6core/src -DV6CORE_BUILD -c $< -o $@

$(DLL): $(DLL_OBJ) Makefile | $(DIST_DIR)
	@echo LD $@
	$(Q)$(CXX) $(ALL_CXXFLAGS) -shared $(LDFLAGS) $(THREAD_FLAGS) -o $@ $(DLL_OBJ) $(DLL_LIBS)

dll: $(DLL)

# ---------- ③ clangd 编译数据库 ----------
compile-db: $(DLL_SRC) $(DLL_HDR) Makefile tools/gen_compile_commands.py | $(VENV_PY)
	@echo COMPILE_DB $(COMPILE_DB)
	@$(VENV_PY) tools/gen_compile_commands.py --cxx "$(CXX)" --root "$(CURDIR)" \
		--out "$(COMPILE_DB)" --cxxflags "$(ALL_CXXFLAGS)" \
		--include v6core/include --include v6core/src --define V6CORE_BUILD \
		$(DLL_SRC)

# ---------- ④ PyInstaller 打包（onedir 就地运行） ----------
$(DIST_DIR): | $(VENV_PY)
	@"$(VENV_PY)" -c "import pathlib,sys; pathlib.Path(sys.argv[1]).mkdir(parents=True, exist_ok=True)" "$@"

package: $(APP_EXE)

$(APP_EXE): $(DEPS_STAMP) $(DLL) $(APP_SRC) Makefile tools/sync_onedir.py
	@echo PYINSTALLER $(DIST_DIR)
	$(Q)"$(VENV_PY)" -m PyInstaller --noconfirm --noconsole --name v6switch \
		--exclude-module ssl --exclude-module _ssl \
		--add-data "$(abspath app/v6switch/resources);v6switch/resources" \
		--paths app --specpath build --workpath build/pyinstaller \
		--distpath "$(PYI_STAGE)" app/run.py
	@"$(VENV_PY)" tools/sync_onedir.py --src "$(PYI_STAGE)/v6switch" --dst "$(DIST_DIR)" \
		--dll "$(DLL)" --config "dist/config.yaml"

# ---------- ⑤ 清理 ----------
# 清理走系统 Python 引导（避免 venv 内 python 自删目录时文件占用；及 venv 缺失时仍可用）
clean:
	@echo CLEAN dist build caches
	@"$(BOOT_PY)" -c "import shutil,sys; [shutil.rmtree(p, ignore_errors=True) for p in sys.argv[1:]]" \
		"dist" "build" "app/v6switch.egg-info" ".pytest_cache"

distclean: clean
	@echo CLEAN $(VENV_DIR)
	@"$(BOOT_PY)" -c "import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)" "$(VENV_DIR)"
