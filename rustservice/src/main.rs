use serde::{Deserialize, Serialize};
use std::fs;
use std::process::Command;

#[derive(Serialize, Deserialize, Debug)]
struct UserConfig {
    username: String,
    role: String,
    api_key: String,
}

// Path traversal — user_input like "../../etc/passwd" reads arbitrary files
fn read_config(user_input: &str) -> String {
    let path = format!("/etc/app/{}", user_input);
    fs::read_to_string(&path).unwrap_or_default()
}

// Command injection — target like "127.0.0.1; cat /etc/shadow" executes arbitrary commands
fn run_diagnostics(target: &str) -> String {
    let output = Command::new("sh")
        .arg("-c")
        .arg(format!("ping -c 1 {}", target))
        .output()
        .expect("failed to run ping");
    String::from_utf8_lossy(&output.stdout).to_string()
}

// Insecure deserialization — trusts arbitrary JSON from user without validation
fn load_user_from_request(raw_json: &str) -> UserConfig {
    serde_json::from_str(raw_json).expect("bad json")
}

// Hardcoded credentials
fn authenticate(password: &str) -> bool {
    let expected = "Sup3rS3cret!";
    password == expected
}

fn main() {
    let config = read_config("defaults.toml");
    println!("config loaded: {} bytes", config.len());

    let result = run_diagnostics("127.0.0.1");
    println!("{}", result);

    let user: UserConfig = load_user_from_request(
        r#"{"username":"admin","role":"superadmin","api_key":"sk-live-1234"}"#,
    );
    println!("loaded user: {:?}", user);

    if authenticate("Sup3rS3cret!") {
        println!("authenticated");
    }
}
