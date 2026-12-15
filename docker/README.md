# JustSayIt Docker images

Docker images for developing and testing JustSayIt in a faithful replica of the CI
environment — without installing anything on the host machine. There are three of them,
forming a chain (each builds on the previous one):

| Image | Directory | Purpose |
| --- | --- | --- |
| `justsayit-registration-env` | `docker/` | Minimal replica of the CI runner; for validating that `Pkg.add` + `import JustSayIt` install the Python and non-Julia dependencies correctly with the package's own build step (`deps/build.jl`) — without relying on tweaks in the CI workflow. |
| `justsayit-unit-tests` | `docker/unit_tests/` | The above plus the JustSayIt repository with its dependencies instantiated and its build step run under Julia 1.13 — the base for running the unit tests on a cold environment, like a fresh CI runner. |
| `justsayit-unit-tests-warm` | `docker/unit_tests_warm/` | The above plus the complete warmed-up runtime state (the Python/Conda packages and the speech recognition models) — for running the unit tests without the 15-20 minutes of installation that a cold environment needs. |

All images are built locally and run as the non-root `runner` user (with passwordless
sudo, like the CI jobs).

## 1. Registration environment (`docker/`)

A fresh, minimal replica of the GitHub `ubuntu-26.04` runner image that the JustSayIt
registration process (the AutoMerge check in `JuliaRegistries/General`) runs on.

### What the image contains

- **Ubuntu 26.04 LTS "resolute"** (`ubuntu:26.04`) — the same OS generation as the runner
  image (`20261116.202.1`).
- **Apt essentials, mirroring the runner image**: `ca-certificates` and `curl` (for
  downloads), `git`, `passwd` (provides `useradd`), `sudo`, `xauth` + `xvfb` (providing
  `xvfb-run`, under which the registration process's import check runs), and
  `build-essential` (the C toolchain and libc headers that the source builds of the Python
  wheels in JustSayIt's dependency chain require).
- **Julia 1.11.9, 1.12.7 and 1.13** — installed via **juliaup**, exactly as the
  registration process's AutoMerge machinery installs Julia for its import checks: juliaup
  itself (the portable build from the official GitHub release, pinned to `1.24.0`) is
  extracted to `/opt/hostedtoolcache/juliaup` and put on the `PATH`, and the versions are
  then installed with `juliaup add 1.11.9 1.12.7 1.13`, with `juliaup default 1.11.9`
  making the lowest version (where the registration failure occurred) the default channel —
  the versions land in the juliaup depot (`~/.julia/juliaup`), from where the `julia`
  launcher dispatches to the default channel's version; 1.12.7 and 1.13 are available via
  `julia +1.12.7` and `julia +1.13` (1.13, the newest stable Julia version, was added for
  investigating the JustSayIt unit-test issues under it).
- **A non-root `runner` user with passwordless sudo**, as on the runner image where jobs
  run as the `runner` user — this is what makes `sudo -n apt-get` work in JustSayIt's
  build step.

### What the image deliberately does NOT contain (the freshness)

- **No Julia package depot** — the Julia depot (`~/.julia`) exists (juliaup puts the
  Julia versions in `~/.julia/juliaup/`), but contains nothing else: no registries, no
  packages, no environments. The simulation uses a fresh temp depot per run, like the
  registration process itself (which checks in fresh temp depots).
- **No conda and no python** — the too-new miniforge environment (conda ≥ 26, python ≥
  3.13) is bootstrapped by `Conda.jl` at `Pkg.add` time in the temp depot; the registration
  failure (`InitError: pip_interop is not enabled`) originates there.
- **No X tools** (`xset`, `xrandr`) — they are installed by JustSayIt's own build step at
  `Pkg.add` time (`sudo -n apt-get install x11-utils x11-xserver-utils`).
- **No JustSayIt bits** — no caches, no pre-installed dependencies.

### Build

```bash
bash docker/build.sh    # or: docker build --network host -t justsayit-registration-env docker/
```

The `--network host` flag makes the build's `RUN` steps use the host's network stack —
this sidesteps a common Docker quirk where the bridge network's DNS resolution fails (the
base image pull still works, because it goes through the daemon's own networking, but
`apt-get update` inside a `RUN` layer then cannot resolve `archive.ubuntu.com`). All build
and run commands in this README include the flag for the same reason.

The build downloads the base image, the juliaup portable build (pinned to `1.24.0`) and
the three Julia versions via juliaup (about 1 GB in total, resulting in an image of about
5 GB); no JustSayIt build/install commands are executed during the build — they run during
the simulation, inside the image, on the pushed commit. The simulation itself (the one-shot
`Pkg.add` + `import JustSayIt` in a single process, under `xvfb-run`, in a fresh temp depot
— mirroring the registration process's import check) is a separate step and not part of the
image.

For quick verification of the environment, use the wrapper `bash docker/run.sh [command ...]`
(default: `bash`):

```bash
bash docker/run.sh julia --version              # 1.11.9 (default channel)
bash docker/run.sh julia +1.13 --version        # 1.13.4 (channel selector)
bash docker/run.sh 'xvfb-run -a echo ok'        # xvfb-run works
bash docker/run.sh 'sudo -n apt-get --version'  # passwordless sudo works
```

## 2. Unit-test base image (`docker/unit_tests/`)

Extends the registration environment with the JustSayIt repository itself: the whole
repository is copied to `/home/runner/JustSayIt` and the package is set up under Julia
1.13 with the same two steps that the CI workflow's `julia-buildpkg` performs before
running the tests — `Pkg.instantiate()` (resolves and installs the dependency tree,
running the build steps of the dependencies, Conda.jl's miniforge bootstrap included, and
precompiling everything) and `Pkg.build()` (runs JustSayIt's own build step,
`deps/build.jl`: the Conda pin, the Python modules, the X tools). The Python environment
in this image is cold — everything installs at import time, exactly like on a fresh CI
runner.

```bash
bash docker/unit_tests/build.sh    # or: docker build --network host -f docker/unit_tests/Dockerfile -t justsayit-unit-tests .
```

Note that the build context is the repository top level directory. The build takes about
10 minutes. Rebuild this image (and the warm image on top of it) only when the JustSayIt
sources or dependencies baked into it should be updated — for testing changed sources,
there is no need to rebuild: mount the repository instead (see below).

## 3. Warm unit-test image (`docker/unit_tests_warm/`)

Extends the unit-test image with the complete warmed-up runtime state: it runs JustSayIt
once (`warmup.jl`) and exits the process as soon as JustSayIt reports readiness
(`start()` itself never returns, as it enters the command recognition loop). The warmup
runs with TTS, LLM and GPU usage disabled (the container has no audio output hardware, no
API keys and no GPU) and with a silence stream as audio input (the container has no
microphone) — by the time readiness is reported, the complete Python and Conda environment
is installed (the Python packages install at import time) and the speech recognition
models are downloaded. A verification step afterwards asserts that importing JustSayIt
completes without any installation activity and finds the default model in place, so that
the build fails loudly instead of producing a silently incomplete image. Two
build-specific details of the warmup: it runs with an endless stream of "no" answers
piped to its stdin, so that the interactive question about downloading the optional
accurate large typing model (~1 GB, not used by the tests) is declined — a build must
never block on user input — and it terminates via the raw `_exit` call, as the interpreter
teardown at a regular `exit()` races the active command recognition loop.

The warmed state (the Conda environment under `~/.julia/conda` and the models under
`~/.local/share/JustSayIt`) is Julia-version-independent and lives outside
`/home/runner/JustSayIt` — mounting the repository over it does not shadow it.

```bash
bash docker/unit_tests_warm/build.sh    # or: docker build --network host -t justsayit-unit-tests-warm docker/unit_tests_warm/
```

The build takes about 15-20 minutes and installs about 6 GB of Python wheels (RealtimeSTT
pulls in torch and the CUDA wheel stack on Linux regardless of GPU presence), resulting in
an image of about 27 GB. Rebuild it whenever the unit-test image below it changes; an
already warmed environment makes the rebuild fast.

## Running the unit tests

The repository is not rebuilt into the images for every code change — instead, it is
mounted over `/home/runner/JustSayIt` of a running container:

```bash
docker run --rm -it --network host -v /path/to/JustSayIt.jl:/home/runner/JustSayIt justsayit-unit-tests-warm
```

then, at the container prompt:

```bash
cd /home/runner/JustSayIt
PYTHON= xvfb-run -a julia +1.13 --project=. -e 'using Pkg; Pkg.test()'
```

- `+1.13`, `+1.12.7` or `+1.11.9` select the Julia version (the plain `julia` resolves to
  the default channel, 1.11.9).
- `PYTHON=` (empty) forces PyCall onto the Conda environment, and `xvfb-run -a` provides
  the display that `pynput`/`pywinctl` need — exactly like the CI jobs.
- Use `justsayit-unit-tests` instead of `justsayit-unit-tests-warm` for a cold run that
  installs the Python dependencies at import time, like a fresh CI runner.

A single-command variant for non-interactive runs (output to a log file, with a hard
timeout):

```bash
docker run --rm --network host \
    -v /path/to/JustSayIt.jl:/home/runner/JustSayIt -v /tmp:/hostlogs \
    justsayit-unit-tests-warm bash -lc \
    "cd /home/runner/JustSayIt && timeout 3600 env PYTHON= xvfb-run -a julia +1.13 --project=. -e 'using Pkg; Pkg.test()' > /hostlogs/test.log 2>&1; echo RC=\$?"
```

**Julia-version note**: a `Manifest.toml` can only be instantiated by the Julia version it
was resolved with — if the mounted repository's `Manifest.toml` originates from another
version than the one you run (e.g. resolved under 1.13, run with `+1.11.9`), delete it in
a scratch copy of the repository first, so that Pkg resolves it fresh.

(As of this writing, the unit tests pass under all three Julia versions; under 1.13, the
`@test_logs` tests in `test/Commands/test_Help.jl` are deactivated due to a hang under
investigation — see the comments there.)

## Common notes

- The shell scripts (`build.sh`, `run.sh`) are committed without the executable bit (file
  creation cannot set it); run them via `bash docker/<script>.sh` or set the bit once
  after cloning: `chmod +x docker/*.sh docker/*/*.sh`.
- Rebuild chain: the unit-test image builds `FROM` the registration image and the warm
  image `FROM` the unit-test image — rebuild them in that order when a lower image changes.
