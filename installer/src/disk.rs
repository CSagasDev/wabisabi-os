// Wabi installer · disk logic: free gaps, what can be reused or shrunk, and the final
// "target" the plan turns into commands. This only calculates; nothing touches a disk.

use crate::system::{Disk, Hardware, Partition};

pub const MIB: u64 = 2048; // sectors of 512 B
pub const GIB: u64 = 1024 * MIB;
/// Own EFI partition (Windows' is small and is never touched)
pub const EFI_GIB: u64 = 2;
/// minimum root, not counting EFI nor the hibernation swapfile
pub const MIN_SYSTEM_GIB: u64 = 20;
/// what stays free for Windows (or other) when shrinking, on top of what it already uses
pub const SHRINK_MARGIN_GIB: u64 = 20;

pub const TYPE_EFI: &str = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b";
pub const TYPE_MSR: &str = "e3c9e316-0b5c-4db8-817d-f92df00215ae";
pub const TYPE_MS_DATA: &str = "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7";
pub const TYPE_MS_RECOVERY: &str = "de94bba4-06d1-4d40-a16a-bfd50179d6ac";

pub const EFI_LABEL: &str = "WABI-EFI";
pub const ROOT_LABEL: &str = "WABI";

pub fn gib(sectors: u64) -> f64 {
    sectors as f64 / GIB as f64
}

pub fn size_text(sectors: u64) -> String {
    let g = gib(sectors);
    if g < 1.0 {
        format!("{} MiB", sectors / MIB)
    } else if g >= 10.0 {
        format!("{g:.0} GiB")
    } else {
        format!("{g:.1} GiB")
    }
}

/// nvme0n1 + 5 = nvme0n1p5; sda + 5 = sda5
pub fn partition_name(disk: &str, n: u32) -> String {
    if disk.chars().last().is_some_and(|c| c.is_ascii_digit()) {
        format!("{disk}p{n}")
    } else {
        format!("{disk}{n}")
    }
}

pub fn align_up(s: u64) -> u64 {
    s.div_ceil(MIB) * MIB
}

pub fn align_down(s: u64) -> u64 {
    s / MIB * MIB
}

/// What Wabi needs: EFI + minimum root + a swapfile the size of the RAM when hibernating.
pub fn minimum_sectors(hibernate: bool, ram_mib: u64) -> u64 {
    let swap = if hibernate { ram_mib.div_ceil(1024) } else { 0 };
    (EFI_GIB + MIN_SYSTEM_GIB + swap) * GIB
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Gap {
    pub start: u64,
    pub end: u64, // exclusive
}

impl Gap {
    pub fn sectors(&self) -> u64 {
        self.end.saturating_sub(self.start)
    }
}

/// Last usable sector: GPT keeps its backup in the last 33 sectors.
fn usable_end(d: &Disk) -> u64 {
    align_down(d.sectors.saturating_sub(34))
}

/// Free gaps of 1 GiB or more, aligned to 1 MiB.
pub fn gaps(d: &Disk) -> Vec<Gap> {
    let mut res = Vec::new();
    let mut cursor = MIB; // the first 1 MiB belongs to the table
    let mut parts: Vec<&Partition> = d.partitions.iter().collect();
    parts.sort_by_key(|p| p.start);
    for p in parts {
        let g = Gap {
            start: align_up(cursor),
            end: align_down(p.start),
        };
        if g.end > g.start && g.sectors() >= GIB {
            res.push(g);
        }
        cursor = cursor.max(p.start + p.sectors);
    }
    let g = Gap {
        start: align_up(cursor),
        end: usable_end(d),
    };
    if g.end > g.start && g.sectors() >= GIB {
        res.push(g);
    }
    res
}

pub fn is_windows(p: &Partition) -> bool {
    (p.fstype == "ntfs" || p.fstype == "BitLocker") && (p.gpt_type == TYPE_MS_DATA || p.gpt_type.is_empty())
}

/// Main Windows partition: the biggest ntfs/BitLocker one, on a disk with EFI or MSR.
pub fn windows_on(d: &Disk) -> Option<&Partition> {
    let has_boot = d
        .partitions
        .iter()
        .any(|p| p.gpt_type == TYPE_MSR || p.gpt_type == TYPE_EFI);
    if !has_boot {
        return None;
    }
    d.partitions.iter().filter(|p| is_windows(p)).max_by_key(|p| p.sectors)
}

pub fn find_windows(hw: &Hardware) -> Option<(&Disk, &Partition)> {
    hw.disks.iter().find_map(|d| windows_on(d).map(|p| (d, p)))
}

/// The EFI partition Windows boots from: an EFI-type partition on the Windows disk that is not ours.
pub fn windows_efi(d: &Disk) -> Option<&Partition> {
    d.partitions
        .iter()
        .find(|p| p.gpt_type == TYPE_EFI && p.gpt_label != EFI_LABEL)
}

/// A Wabi install: EFI and root with our GPT labels.
pub fn wabi_on(d: &Disk) -> Option<(&Partition, &Partition)> {
    let efi = d.partitions.iter().find(|p| p.gpt_label == EFI_LABEL)?;
    let root = d.partitions.iter().find(|p| p.gpt_label == ROOT_LABEL)?;
    Some((efi, root))
}

pub fn find_wabi(hw: &Hardware) -> Option<(&Disk, &Partition, &Partition)> {
    hw.disks.iter().find_map(|d| wabi_on(d).map(|(e, r)| (d, e, r)))
}

/// Why a partition cannot be erased to put Wabi in its place (None = it can).
/// Returns an i18n key.
pub fn why_not_reuse(d: &Disk, p: &Partition, minimum: u64) -> Option<&'static str> {
    if p.gpt_type == TYPE_EFI {
        return Some("disk.no_reuse.efi");
    }
    if p.gpt_type == TYPE_MSR || p.gpt_type == TYPE_MS_RECOVERY {
        return Some("disk.no_reuse.windows_reserved");
    }
    if windows_on(d).is_some_and(|w| w.path == p.path) {
        return Some("disk.no_reuse.windows");
    }
    if p.sectors < minimum {
        return Some("disk.no_reuse.too_small");
    }
    None
}

/// Why a partition cannot be shrunk (None = it can). Returns an i18n key.
pub fn why_not_shrink(p: &Partition, minimum: u64) -> Option<&'static str> {
    match p.fstype.as_str() {
        "BitLocker" => return Some("disk.no_shrink.bitlocker"),
        "ntfs" | "ext4" => {}
        _ => return Some("disk.no_shrink.fstype"),
    }
    if p.sectors < minimum + SHRINK_MARGIN_GIB * GIB {
        return Some("disk.no_shrink.too_small");
    }
    None
}

/// What will be done to the disk, already resolved. The plan turns it into commands.
#[derive(Debug, Clone)]
pub enum Target {
    WholeDisk {
        disk: String,
    },
    /// EFI + root inside a free gap (also when a partition is erased first)
    Gap {
        disk: String,
        gap: Gap,
        erase: Option<Partition>,
    },
    Shrink {
        disk: String,
        partition: Partition,
        new_size: u64,
        gap: Gap,
    },
    Reinstall {
        disk: String,
        efi: Partition,
        root: Partition,
        encrypted: bool,
    },
}

impl Target {
    pub fn disk(&self) -> &str {
        match self {
            Target::WholeDisk { disk }
            | Target::Gap { disk, .. }
            | Target::Shrink { disk, .. }
            | Target::Reinstall { disk, .. } => disk,
        }
    }

    /// Does it destroy data that is not Wabi's? (decides the typed confirmation)
    pub fn destructive(&self) -> bool {
        match self {
            Target::WholeDisk { .. } => true,
            Target::Gap { erase, .. } => erase.is_some(),
            Target::Shrink { .. } | Target::Reinstall { .. } => false,
        }
    }

    /// Sectors available to Wabi (EFI + root).
    pub fn space(&self, hw: &Hardware) -> u64 {
        match self {
            Target::WholeDisk { disk } => hw
                .disks
                .iter()
                .find(|d| &d.path == disk)
                .map(|d| usable_end(d) - MIB)
                .unwrap_or(0),
            Target::Gap { gap, .. } | Target::Shrink { gap, .. } => gap.sectors(),
            Target::Reinstall { root, .. } => root.sectors,
        }
    }
}

/// Free partition numbers (sgdisk uses the lowest; we pin them so we know the names).
pub fn free_numbers(d: &Disk, count: usize, freed: Option<u32>) -> Vec<u32> {
    let used: Vec<u32> = d
        .partitions
        .iter()
        .map(|p| p.number)
        .filter(|n| Some(*n) != freed)
        .collect();
    (1..).filter(|n| !used.contains(n)).take(count).collect()
}

/// The gap left after shrinking: from the new end to the next partition or the end of the disk.
pub fn gap_after_shrink(d: &Disk, p: &Partition, new_size: u64) -> Gap {
    let start = align_up(p.start + new_size);
    let end = d
        .partitions
        .iter()
        .filter(|x| x.start > p.start)
        .map(|x| align_down(x.start))
        .min()
        .unwrap_or_else(|| usable_end(d));
    Gap { start, end }
}

/// Gap left by erasing a partition (plus whatever free space is next to it).
pub fn gap_after_erase(d: &Disk, p: &Partition) -> Gap {
    let before = d
        .partitions
        .iter()
        .filter(|x| x.start < p.start)
        .map(|x| x.start + x.sectors)
        .max()
        .unwrap_or(MIB);
    let after = d
        .partitions
        .iter()
        .filter(|x| x.start > p.start)
        .map(|x| x.start)
        .min()
        .unwrap_or_else(|| usable_end(d));
    Gap {
        start: align_up(before),
        end: align_down(after),
    }
}
