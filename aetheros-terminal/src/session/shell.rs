//! Persistent-shell helpers.

use crate::PtyCommand;

pub(crate) fn default_shell_command() -> PtyCommand {
    // Do not execute an arbitrary path from the inherited SHELL environment:
    // it is process environment, not an authenticated terminal configuration.
    // Select a platform default from fixed executable locations instead.
    #[cfg(windows)]
    {
        PtyCommand::new("cmd.exe").arg("/Q")
    }

    #[cfg(unix)]
    {
        if std::path::Path::new("/bin/bash").is_file() {
            return PtyCommand::new("/bin/bash")
                .arg("--norc")
                .arg("--noprofile");
        }
        PtyCommand::new("/bin/sh")
    }

    #[cfg(not(any(unix, windows)))]
    {
        PtyCommand::new("sh")
    }
}
