//! Learn: study a GitHub repository with a local agent CLI and browse the
//! generated architecture, wiki pages and source references.
pub mod commands;
mod discover;
mod fetch;
mod generate;
mod github;
mod inventory;
mod jobs;
pub mod models;
#[cfg(test)]
mod real_tests;
mod store;
mod tutor;
mod website;

pub const LEARN_EVENT: &str = "loom://learn-event";
