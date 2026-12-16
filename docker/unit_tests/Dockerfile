# The JustSayIt unit-test image: the registration-environment image (justsayit-registration-env,
# see docker/Dockerfile - rebuild that one first, as this image extends it) extended with the
# JustSayIt package repository itself, its dependencies instantiated and its own build step run
# under Julia 1.13 - the newest stable Julia version, under which the JustSayIt unit tests
# currently fail in CI while passing under 1.11 and 1.12.
#
# docker build --network host -f docker/unit_tests/Dockerfile -t justsayit-unit-tests .
# (from the JustSayIt repository top level directory; the whole repository is the build context
# and is copied into the image at /home/runner/JustSayIt, owned by the runner user - the package
# manager writes the Manifest and the build log into the source tree, so the copy must be
# writable by the user the tests run as).
#
# The image is rebuilt whenever the JustSayIt sources change; to develop without rebuilding,
# mount the repository over the same path instead (the depot caches under /home/runner/.julia
# stay valid, as the Manifest resolves from the repository's own Project.toml).

FROM justsayit-registration-env:latest

COPY --chown=runner:runner . /home/runner/JustSayIt

USER runner
WORKDIR /home/runner/JustSayIt

# Activate the repository's own Project.toml (`--project=.` does exactly that) and instantiate
# the package: this resolves and installs the whole dependency tree from the General registry,
# running the build steps of the dependencies (Conda.jl's bootstrap of miniforge included).
RUN julia +1.13 --project=. -e 'using Pkg; Pkg.instantiate()'

# Run JustSayIt's own build step (deps/build.jl: the Conda pin, the Python modules, the X
# tools) - the same step the CI workflow's julia-buildpkg runs before julia-runtest, and the
# state its unit tests run in.
RUN julia +1.13 --project=. -e 'using Pkg; Pkg.build()'
