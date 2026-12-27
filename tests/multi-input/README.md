# Multi-input filter source parity smoke

The Android v3.2.2 custom filter convention is supported by the iOS source
framework: inputImageTexture is the source on texture unit 0; additional
2D texture samplers named inputTexture0, inputTexture1, ... use units 1, 2,
... respectively. Supply the complete initial array and keep its count
fixed. An invalid update returns false and retains the previous inputs.

The C++ factory CGE::CGEMultiInputFilter::create(vertex, fragment, textures,
count) returns an owning pointer, or null on failure; a null vertex shader
selects CGE's default position-only vertex shader. All texture IDs are
borrowed GL_TEXTURE_2D objects (not cube-map textures); the caller keeps them
alive until replaced. The liveness check does not probe texture targets. All calls must use
the owning GL context. If a borrowed texture becomes invalid or aliases the
destination, rendering copies the source instead of sampling it. C++ callers
can use the inherited setAdditionalUniformParameter API for scalar, vector,
and other non-sampler uniforms. The filter establishes its own source and
auxiliary sampler bindings afterward, so units 0 through the auxiliary count
remain reserved; do not use UniformParameters to supply extra texture samplers.

Objective-C callers can use CGEMultiInputFilterWrapper. The wrapper owns its
filter until takeNativeFilter transfers it exactly once; use the returned
pointer with an existing CGE handler that takes ownership. Then invalidate
the wrapper before the handler replaces/destroys the filter. A borrowed
wrapper may still replace the auxiliary inputs until invalidated. No texture
ownership is transferred. Call destruction/invalidation on the owning GL
context. This does not change any pre-existing filter or wrapper behavior.

## Build and run

Build the current source framework using scripts/check-ios-simulator-build.sh.
With the resulting simulator cge.framework:

    ./tests/multi-input/build-smoke.sh /path/to/cge.framework /tmp/cge-multi-input

This builds the real ARM64 simulator fixture, but does **not** run it.
To run, explicitly provide a disposable, already booted iOS simulator ID:

    SMOKE_SIM_UDID=<disposable-UDID> ./tests/multi-input/build-smoke.sh /path/to/cge.framework /tmp/cge-multi-input

The executable uses the ordinary CGESharedGLContext GLES 2 path, verifies
GL_VERSION, and uses two independent synthetic input textures and a source
texture. It compares every output pixel against known RGBA values before and
after an input swap, including an asymmetric 2x2 pattern that detects vertical
and horizontal mirroring. It also checks invalid counts, null/zero
inputs, preservation of the previous valid inputs, destination feedback
prevention, deleted texture fallback, transfer-once and borrowed texture
lifetime through both the C++ and Objective-C ownership paths. Additional
checks use two nonzero scalar gain values, deliberately conflicting sampler
assignments, and two distinct ivec3 values to verify inherited uniforms and
reserved bindings. A distinct
source pixel ensures deleted-texture fallback must actually draw. The runner does not access camera, Photos or user data, and removes
only the fixture app. It clears only the fixture's previous result after install
and refuses to accept a stale result. It does not configure or boot a simulator.

For result-validator regression checks (including Python optimization and
malformed input), run:

    python3 tests/multi-input/test-validator.py

Simulator success is not proof of physical-device GPU or older runtime support.
