# Root directory of the project
ROOT=$(dir $(abspath $(firstword $(MAKEFILE_LIST))))

# Platform detection for local builds
UNAME_S := $(shell uname -s)
UNAME_M := $(shell uname -m)

# Python command (can be overridden: make PYTHON=python3.11 build-local)
PYTHON ?= python

# Default safe optimization flags for local builds
BASE_CFLAGS := -O3

# Platform-specific compiler flags
ifeq ($(UNAME_S),Darwin)
    ifeq ($(UNAME_M),arm64)
        # Apple Silicon (M1/M2/M3/M4)
        PLATFORM_CFLAGS := -mcpu=apple-m1 -mtune=apple-m1
        LIB_EXT := dylib
    else
        # Intel Mac
        PLATFORM_CFLAGS := -march=native -mtune=native
        LIB_EXT := dylib
    endif
else ifeq ($(UNAME_S),Linux)
    # Linux
    PLATFORM_CFLAGS := -march=native -mtune=native
    LIB_EXT := so
else
    # Windows/MinGW or other
    PLATFORM_CFLAGS := -march=native
    LIB_EXT := dll
endif

# Final compilation flags (can be overridden: make CFLAGS="-O3 -march=native" build-local)
CFLAGS ?= $(BASE_CFLAGS) $(PLATFORM_CFLAGS)

# ==========================================
# Docker-based builds (original workflow)
# ==========================================

.PHONY: all build docker-build upload clean release-all

all: docker-build build

# Build Python wheel using Docker container
build:
	@echo "Building wheel with Docker..."
	# Create wheel destination directory
	mkdir -p ${ROOT}/dist
	# Build wheel inside Docker container
	docker run \
		--rm -t \
		-v ${ROOT}:/apriltag \
		-v ${ROOT}/dist:/out \
		pyapriltags:wheel-python3

# Build Docker image for wheel compilation
docker-build:
	@echo "Building Docker image..."
	# Create build environment
	docker build \
		-t pyapriltags:wheel-python3 \
		${ROOT}

# Upload wheels to PyPI
upload:
	@echo "Uploading to PyPI..."
	twine upload ${ROOT}/dist/*

# Clean all build artifacts
clean:
	@echo "Cleaning Docker build artifacts..."
	rm -rf ${ROOT}/dist/*

# Build and release all wheels
release-all:
	@echo "Building and releasing all wheels..."
	# Build wheels
	make build
	# Push wheels to PyPI
	make upload

# ==========================================
# Local builds (without Docker)
# ==========================================

.PHONY: build-local install-local clean-local test-local help-local

# Show help for local build targets
help-local:
	@echo "Local build targets (no Docker required):"
	@echo ""
	@echo "  make build-local     - Build C library and Python wheel locally"
	@echo "  make install-local   - Build and install to active Python environment"
	@echo "  make clean-local     - Clean local build artifacts"
	@echo "  make test-local      - Test the local installation"
	@echo "  make help-local      - Show this help message"
	@echo ""
	@echo "Platform info:"
	@echo "  OS:        $(UNAME_S)"
	@echo "  CPU:       $(UNAME_M)"
	@echo "  CFLAGS:    $(CFLAGS)"
	@echo "  Lib ext:   .$(LIB_EXT)"
	@echo "  Python:    $(shell which $(PYTHON))"
	@echo ""
	@echo "Examples:"
	@echo "  make build-local                           # Use default flags"
	@echo "  CFLAGS=\"-O3 -march=native\" make build-local  # Custom flags"
	@echo "  PYTHON=python3.11 make install-local       # Specific Python version"

# Build AprilTag C library and Python wheel locally
build-local:
	@echo "=== Local build (without Docker) ==="
	@echo "Platform: $(UNAME_S) $(UNAME_M)"
	@echo "CFLAGS:   $(CFLAGS)"
	@echo ""
	# Build C library with CMake
	@echo "Building AprilTag C library..."
	cd ${ROOT}/apriltags && mkdir -p build && cd build && \
		cmake -DCMAKE_BUILD_TYPE=Release \
		      -DCMAKE_C_FLAGS="$(CFLAGS)" \
		      -DCMAKE_CXX_FLAGS="$(CFLAGS)" .. && \
		cmake --build . --config Release
	@echo ""
	# Copy compiled library to Python package directory
	@echo "Copying library to Python package..."
	@if [ -f ${ROOT}/apriltags/build/libapriltag.$(LIB_EXT) ]; then \
		cp ${ROOT}/apriltags/build/libapriltag.$(LIB_EXT) ${ROOT}/pyapriltags/; \
		echo "✓ Copied libapriltag.$(LIB_EXT)"; \
	else \
		echo "✗ Error: Library not found at apriltags/build/libapriltag.$(LIB_EXT)"; \
		exit 1; \
	fi
	@echo ""
	# Build Python wheel
	@echo "Building Python wheel..."
	$(PYTHON) -m pip wheel --no-deps --wheel-dir=${ROOT}/dist .
	@echo ""
	@echo "✓ Build complete! Wheel saved to dist/"

# Build and install to active Python environment
install-local: build-local
	@echo "=== Installing to Python environment ==="
	# Uninstall existing version if present
	$(PYTHON) -m pip uninstall -y pyapriltags || true
	# Install newly built wheel
	$(PYTHON) -m pip install ${ROOT}/dist/pyapriltags-*.whl
	@echo "✓ Installation complete!"

# Clean local build artifacts
clean-local:
	@echo "=== Cleaning local build artifacts ==="
	rm -rf ${ROOT}/apriltags/build
	rm -f ${ROOT}/pyapriltags/*.dylib ${ROOT}/pyapriltags/*.so ${ROOT}/pyapriltags/*.dll
	find ${ROOT} -name "*.pyc" -delete
	find ${ROOT} -name "__pycache__" -type d -exec rm -rf {} + 2>/dev/null || true
	@echo "✓ Clean complete!"

# Test the installed package
test-local:
	@echo "=== Testing installation ==="
	# Test import
	$(PYTHON) -c "import pyapriltags; print('✓ Import successful')"
	# Test Detector creation
	$(PYTHON) -c "import pyapriltags as p; d=p.Detector(families='tag36h11'); print('✓ Detector created successfully')"
	@echo "✓ All tests passed!"
