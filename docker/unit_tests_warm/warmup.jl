# Runs JustSayIt once until it reports readiness, so that the runtime state it builds up
# - the Python and Conda packages installed at import time and the speech recognition
# models downloaded at initialization - is baked into the image and test runs start on a
# warm environment. As start() never returns (it enters the command recognition loop), a
# logger that exits the process when the readiness message is printed is installed around
# the call.

using JustSayIt
using Logging
import Logging: AbstractLogger, ConsoleLogger, handle_message, shouldlog, min_enabled_level, catch_exceptions

struct ReadinessExitLogger <: AbstractLogger
    inner::ConsoleLogger
end

min_enabled_level(logger::ReadinessExitLogger) = min_enabled_level(logger.inner)
shouldlog(logger::ReadinessExitLogger, args...) = shouldlog(logger.inner, args...)
catch_exceptions(logger::ReadinessExitLogger) = catch_exceptions(logger.inner)

function handle_message(logger::ReadinessExitLogger, level, msg, _module, group, id, file, line; kwargs...)
    if (level == Logging.Info) && occursin("I'm ready", string(msg))
        @async begin
            sleep(1.0) # Let the readiness message finish printing before the process is exited.
            println("Warmup completed; exiting.")
            flush(stdout); flush(stderr)
            # Exit the process directly, bypassing the interpreter teardown: the command
            # recognition loop keeps the Python interpreter in use, and tearing it down
            # while a call into it is active (as the atexit hooks would) crashes the
            # exiting process.
            ccall(:_exit, Cvoid, (Cint,), 0)
        end
    end
    return handle_message(logger.inner, level, msg, _module, group, id, file, line; kwargs...)
end

with_logger(ReadinessExitLogger(ConsoleLogger(stderr, Logging.Info))) do
    start(use_llm=false, use_tts=false, use_gpu=false, audio_input_cmd=`cat /dev/zero`)
end
