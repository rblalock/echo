//! Drag-and-drop file/folder sender over Echo's side file lane (Lane 5).

use crate::transport::{recv_file, send_file};
use crate::wire::{
    FILE_CREDIT_WINDOW, FILE_DATA_MAX_BYTES, FILE_OFFER_MAX_ITEMS, FileItem, FileMessage,
    FilePurpose, fit_wire_text, is_allowed_path_part,
};
use anyhow::{Context, Result, bail};
use quinn::Connection;
use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

struct WalkItem {
    wire_path: Vec<String>,
    disk_path: PathBuf,
    changed: u64,
    item: FileItem,
}

/// Sends a dropped local file or folder to the Mac at normalized display coordinates `(x, y)`.
pub async fn send_dropped_path(conn: &Connection, path: PathBuf, x: u16, y: u16) -> Result<String> {
    let mut items = Vec::new();
    let mut total_bytes = 0u64;
    let root_name = path
        .file_name()
        .map(|n| fit_wire_text(&n.to_string_lossy()))
        .filter(|n| is_allowed_path_part(n))
        .context("dropped path has no valid file name")?;

    walk_path(&path, vec![root_name.clone()], &mut items, &mut total_bytes)?;
    if items.is_empty() || items.len() as u32 > FILE_OFFER_MAX_ITEMS {
        bail!("unsupported number of dropped items: {}", items.len());
    }

    let (mut tx, mut rx) = conn.open_bi().await.context("opening file lane stream")?;
    tx.write_all(&[crate::wire::Lane::File as u8])
        .await
        .context("writing file lane byte")?;

    send_file(
        &mut tx,
        &FileMessage::Offer {
            purpose: FilePurpose::Dropped,
            x,
            y,
            items: items.len() as u32,
            bytes: total_bytes,
            name: root_name.clone(),
        },
    )
    .await?;

    match recv_file(&mut rx).await? {
        FileMessage::Accept => {}
        FileMessage::Refuse(r) => bail!("Mac refused file drop: {r:?}"),
        FileMessage::Failed(f) => bail!("file drop failed: {f:?}"),
        other => bail!("unexpected response to file offer: {other:?}"),
    }

    let mut credit: usize = FILE_CREDIT_WINDOW;

    for entry in &items {
        let msg = FileMessage::Entry {
            path: entry.wire_path.clone(),
            changed: entry.changed,
            item: entry.item.clone(),
        };
        let encoded = msg.encode();
        wait_for_credit(&mut rx, &mut credit, encoded.len()).await?;
        tx.write_all(&encoded).await.context("sending FileEntry")?;
        credit -= encoded.len();

        if let FileItem::File { size, .. } = entry.item
            && size > 0
        {
            let data = tokio::fs::read(&entry.disk_path)
                .await
                .with_context(|| format!("reading {}", entry.disk_path.display()))?;
            // Send in chunks well under FILE_DATA_MAX_BYTES to avoid crowding video/input.
            const CHUNK: usize = 32 * 1024;
            let chunk_size = CHUNK.min(FILE_DATA_MAX_BYTES);
            for chunk in data.chunks(chunk_size) {
                let data_msg = FileMessage::Data(chunk.to_vec()).encode();
                wait_for_credit(&mut rx, &mut credit, data_msg.len()).await?;
                tx.write_all(&data_msg).await.context("sending FileData")?;
                credit -= data_msg.len();
            }
        }
    }

    send_file(&mut tx, &FileMessage::Done).await?;
    let _ = tx.finish();

    loop {
        match recv_file(&mut rx).await? {
            FileMessage::Credit { .. } => continue,
            FileMessage::Landed { outcome, name } => {
                return Ok(format!("{name} ({outcome:?})"));
            }
            FileMessage::Failed(f) => bail!("Mac failed receiving drop: {f:?}"),
            FileMessage::Refuse(r) => bail!("Mac refused drop: {r:?}"),
            other => bail!("unexpected final file message: {other:?}"),
        }
    }
}

async fn wait_for_credit(
    rx: &mut quinn::RecvStream,
    credit: &mut usize,
    needed: usize,
) -> Result<()> {
    while *credit < needed {
        match recv_file(rx).await? {
            FileMessage::Credit { bytes } => {
                *credit = (*credit + bytes as usize).min(FILE_CREDIT_WINDOW);
            }
            FileMessage::Failed(f) => bail!("transfer failed mid-flight: {f:?}"),
            FileMessage::Refuse(r) => bail!("transfer refused mid-flight: {r:?}"),
            other => bail!("unexpected message while waiting for credit: {other:?}"),
        }
    }
    Ok(())
}

fn walk_path(
    disk_path: &Path,
    wire_path: Vec<String>,
    out: &mut Vec<WalkItem>,
    total_bytes: &mut u64,
) -> Result<()> {
    let meta = fs::symlink_metadata(disk_path)
        .with_context(|| format!("stat {}", disk_path.display()))?;
    let changed = meta
        .modified()
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| d.as_secs())
        .unwrap_or(0);

    if meta.is_file() {
        let size = meta.len();
        let runs = meta.permissions().mode() & 0o111 != 0;
        *total_bytes += size;
        out.push(WalkItem {
            wire_path,
            disk_path: disk_path.to_path_buf(),
            changed,
            item: FileItem::File { size, runs },
        });
    } else if meta.is_dir() {
        out.push(WalkItem {
            wire_path: wire_path.clone(),
            disk_path: disk_path.to_path_buf(),
            changed,
            item: FileItem::Folder,
        });
        let mut children: Vec<_> = fs::read_dir(disk_path)?
            .filter_map(|e| e.ok())
            .collect();
        children.sort_by_key(|e| e.file_name());
        for entry in children {
            let name = fit_wire_text(&entry.file_name().to_string_lossy());
            if !is_allowed_path_part(&name) {
                continue;
            }
            let mut child_wire = wire_path.clone();
            child_wire.push(name);
            walk_path(&entry.path(), child_wire, out, total_bytes)?;
        }
    }
    Ok(())
}
