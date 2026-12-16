# The warm JustSayIt unit-test image: the unit-test image (justsayit-unit-tests, see
# docker/unit_tests/Dockerfile - rebuild that one first, as this image extends it)
# extended with the complete JustSayIt runtime state - the Python and Conda packages
# (installed by the package's import initialization) and the speech recognition models
# (downloaded by the package's initialization) - so that test runs start on a warm
# environment and no longer need to install the Python dependencies at import time on
# every container start.
#
# The runtime state is created simply by using JustSayIt once: warmup.jl starts JustSayIt
# with TTS, LLM and GPU usage disabled (the container has no audio output hardware, no
# API keys and no GPU) and with a silence stream as audio input (the container has no
# microphone), and exits the process as soon as JustSayIt reports readiness (start()
# itself never returns, as it enters the command recognition loop).
#
# The warmup runs under Julia 1.13, the version the unit-test image is instantiated for;
# the state it creates (the Conda environment and the models, both under /home/runner)
# is Julia-version-independent and therefore serves the other Julia versions equally.
#
# docker build --network host -t justsayit-unit-tests-warm docker/unit_tests_warm/
# (see docker/unit_tests_warm/build.sh; --network host as always on this machine, where
# the build layers cannot resolve DNS over the default bridge network)
#
# Note: JustSayIt's own source tree is carried over from the unit-test image; to test
# modified sources, mount the repository over /home/runner/JustSayIt - the runtime state
# this image adds lives outside that path and is not affected by the mount.

FROM justsayit-unit-tests:latest

COPY --chown=runner:runner warmup.jl /home/runner/warmup.jl

USER runner
WORKDIR /home/runner/JustSayIt

# Run JustSayIt once until it reports readiness; the hard timeout makes the build fail
# loudly instead of producing a silently incomplete image if readiness is never reached
# (e.g., due to a slow download or an import failure). The default configuration asks
# interactively whether to download the optional accurate large speech recognition model
# for the type language (~1 GB, not used by the tests, which configure the small models
# explicitly); a build must never block on user input, so an endless stream of "no"
# answers is piped in to decline it (and any other interactive question) - with no
# question pending, the answers are simply never read.
RUN yes no | timeout 2700 env PYTHON= xvfb-run -a julia +1.13 --startup-file=no --project=. /home/runner/warmup.jl

# Verify the warmed state: importing the package must complete without any installation
# activity and find the default speech recognition model in place.
RUN env PYTHON= xvfb-run -a julia +1.13 --startup-file=no --project=. -e 'using JustSayIt; @assert isdir(joinpath(JustSayIt.VOSK_MODELDIR_PREFIX, "vosk-model-small-en-us-0.15"))'
