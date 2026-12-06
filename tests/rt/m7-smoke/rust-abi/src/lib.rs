// SPDX-License-Identifier: MIT
use std::hash::{BuildHasher, RandomState};
use std::process::Command;

#[unsafe(no_mangle)]
pub extern "C" fn m7_std_probe() -> i32 {
    let worker = std::thread::spawn(|| RandomState::new().hash_one("m7 rust thread"));
    let Ok(worker_hash) = worker.join() else {
        return 1;
    };
    if worker_hash == RandomState::new().hash_one("m7 rust thread") {
        return 2;
    }

    let child = Command::new("cmd.exe")
        .args(["/d", "/c", "echo M7_RUST_CHILD"])
        .output();
    match child {
        Ok(output) if output.status.success() && output.stdout.starts_with(b"M7_RUST_CHILD") => 0,
        _ => 3,
    }
}
