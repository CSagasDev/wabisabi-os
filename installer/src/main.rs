// Wabi installer · entry point. Without --real it is a simulation: it never writes to disks, users, boot or the
// registry. With --real, and only as root from a live USB, it runs the plan. `--answers file.toml` works without an
// interface (used by the tests).

use wabi_installer::answers::Answers;
use wabi_installer::i18n::I18n;
use wabi_installer::{packages, plan, system, tui};
use std::path::PathBuf;
use std::process::ExitCode;

#[derive(Default)]
struct Cli {
    answers: Option<PathBuf>,
    hardware: Option<PathBuf>,
    packages_dir: Option<PathBuf>,
    out: Option<PathBuf>,
    lang: Option<String>,
    real: bool,
    print: bool,
    dump_hardware: bool,
    help: bool,
}

fn parse_args() -> Result<Cli, String> {
    let mut cli = Cli::default();
    let mut args = std::env::args().skip(1);
    while let Some(a) = args.next() {
        let mut value = |name: &str| args.next().ok_or_else(|| format!("{name} needs a value"));
        match a.as_str() {
            "--answers" => cli.answers = Some(value("--answers")?.into()),
            "--hardware" => cli.hardware = Some(value("--hardware")?.into()),
            "--packages-dir" => cli.packages_dir = Some(value("--packages-dir")?.into()),
            "--out" => cli.out = Some(value("--out")?.into()),
            "--lang" => cli.lang = Some(value("--lang")?),
            "--real" => cli.real = true,
            "--print" => cli.print = true,
            "--dump-hardware" => cli.dump_hardware = true,
            "-h" | "--help" => cli.help = true,
            other => return Err(format!("unknown option: {other}")),
        }
    }
    Ok(cli)
}

const HELP: &str = "wabi-installer (without --real it is a simulation: it builds a plan, it does not run it)

  wabi-installer                     full-screen guided installer
  wabi-installer --answers FILE      no interface: read the answers from FILE (.toml) and build the plan
Options:
  --hardware FILE      use this hardware description (.toml) instead of detecting it
  --packages-dir DIR   folder with official.txt, cachyos.txt, wabi.txt, aur.txt, hardware.txt
  --out FILE           where to save the plan (default: ./wabi-install-plan.sh)
  --lang CODE          interface language (es, en); with --answers it comes from `language`
  --print              with --answers: also print the plan
  --dump-hardware      print the detected hardware as .toml (to make test fixtures) and exit
  --real               real installation: it runs the plan (only as root, from a live USB)";

/// Runs the plan showing what it does; everything also goes to /run/wabi/install.log (and from there to the new system).
fn install(plan: &str, password: &str, t: &I18n) -> ExitCode {
    const SCRIPT: &str = "/run/wabi/plan.sh";
    if let Err(e) = std::fs::create_dir_all("/run/wabi").and_then(|_| std::fs::write(SCRIPT, plan)) {
        eprintln!("{SCRIPT}: {e}");
        return ExitCode::from(1);
    }
    println!("{}", t.t("cli.real_start"));
    let status = std::process::Command::new("bash")
        .args(["-o", "pipefail", "-c", "bash /run/wabi/plan.sh 2>&1 | tee /run/wabi/install.log"])
        .env("WABI_PASSWORD", password)
        .stdin(std::process::Stdio::null()) // a program that asks something gets its default answer, it does not wait
        .status();
    if status.is_ok_and(|s| s.success()) {
        println!("\n{}", t.t("cli.real_done"));
        ExitCode::SUCCESS
    } else {
        eprintln!("\n{}", t.t("cli.real_failed"));
        ExitCode::from(1)
    }
}

fn main() -> ExitCode {
    let cli = match parse_args() {
        Ok(c) => c,
        Err(e) => {
            eprintln!("{e}\n\n{HELP}");
            return ExitCode::from(2);
        }
    };
    if cli.help {
        println!("{HELP}");
        return ExitCode::SUCCESS;
    }
    let mut t = I18n::new(cli.lang.as_deref().unwrap_or("es"));

    if cli.real {
        if !system::on_live_usb() {
            eprintln!("{}", t.t("cli.real_not_live"));
            return ExitCode::from(2);
        }
        if !system::is_root() {
            eprintln!("{}", t.t("cli.real_not_root"));
            return ExitCode::from(2);
        }
    }

    if cli.dump_hardware {
        match toml::to_string(&system::detect()) {
            Ok(text) => {
                print!("{text}");
                return ExitCode::SUCCESS;
            }
            Err(e) => {
                eprintln!("{e}");
                return ExitCode::from(1);
            }
        }
    }

    let hw = match &cli.hardware {
        Some(p) => match system::Hardware::load(p) {
            Ok(h) => h,
            Err(e) => {
                eprintln!("{e}");
                return ExitCode::from(1);
            }
        },
        None => system::detect(),
    };
    let Some(dir) = packages::find_dir(cli.packages_dir.as_deref()) else {
        eprintln!("{}", t.t("cli.no_packages"));
        return ExitCode::from(1);
    };
    let pk = match packages::load(&dir) {
        Ok(p) => p,
        Err(e) => {
            eprintln!("{e}");
            return ExitCode::from(1);
        }
    };
    let out = cli
        .out
        .clone()
        .unwrap_or_else(|| PathBuf::from("wabi-install-plan.sh"));

    if let Some(file) = &cli.answers {
        let a = match Answers::load(file) {
            Ok(a) => a,
            Err(e) => {
                eprintln!("{e}");
                return ExitCode::from(1);
            }
        };
        if cli.lang.is_none() {
            t.set_language(&a.ui_language());
        }
        return match plan::build(&a, &hw, &pk, &t) {
            Ok(p) => {
                let text = p.render();
                if let Err(e) = std::fs::write(&out, &text) {
                    eprintln!("{}: {e}", out.display());
                    return ExitCode::from(1);
                }
                if cli.print {
                    print!("{text}");
                }
                println!(
                    "{}",
                    t.tf(
                        "cli.plan_saved",
                        &[out.display().to_string(), p.command_count().to_string()]
                    )
                );
                if cli.real {
                    return install(&text, &a.user.password, &t);
                }
                ExitCode::SUCCESS
            }
            Err(errors) => {
                eprintln!("{}", t.t("cli.invalid"));
                for e in errors {
                    eprintln!("  - {e}");
                }
                ExitCode::from(1)
            }
        };
    }

    // interface: starts from sensible defaults; the user fills in the rest
    match tui::App::new(hw, pk, Answers::default(), out, cli.real).run() {
        Ok(Some(go)) => {
            t.set_language(&go.language);
            install(&go.plan, &go.password, &t)
        }
        Ok(None) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("{e}");
            ExitCode::from(1)
        }
    }
}
