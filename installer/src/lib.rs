// Wabi installer. Simulation only: it reads the system, asks, validates and writes a PLAN
// (the exact commands, in order). Nothing here writes to disks, users, boot or the registry.

pub mod answers;
pub mod disk;
pub mod i18n;
pub mod locale;
pub mod packages;
pub mod plan;
pub mod system;
pub mod tui;
