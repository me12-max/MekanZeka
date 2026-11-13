//! Per-session bounded output buffer with monotonic cursor.
//!
//! Drop-oldest policy: when capacity is exceeded the oldest bytes are evicted
//! and the absolute `start` cursor advances. Readers that lag behind observe
//! `BufferedRead.truncated = true`.

use super::state::{BufferedRead, OutputCursor};

/// Ring-style buffer: keeps at most `capacity` bytes, tracks a global write cursor.
#[derive(Debug)]
pub(crate) struct SessionOutputBuffer {
    data: Vec<u8>,
    /// Absolute index of `data[0]` in the stream.
    start: u64,
    /// Absolute index of the next byte to be written.
    end: u64,
    capacity: usize,
    /// Total bytes dropped from the front over the lifetime of this buffer.
    dropped_bytes: u64,
    /// Number of append calls that caused an eviction.
    truncation_events: u64,
}

impl SessionOutputBuffer {
    pub fn new(capacity: usize) -> Self {
        Self {
            data: Vec::new(),
            start: 0,
            end: 0,
            capacity: capacity.max(1),
            dropped_bytes: 0,
            truncation_events: 0,
        }
    }

    /// Append bytes. Returns `true` if older data was evicted.
    pub fn append(&mut self, chunk: &[u8]) -> bool {
        if chunk.is_empty() {
            return false;
        }
        self.data.extend_from_slice(chunk);
        self.end += chunk.len() as u64;
        // Evict from the front if over capacity (drop-oldest).
        if self.data.len() > self.capacity {
            let overflow = self.data.len() - self.capacity;
            self.data.drain(..overflow);
            self.start += overflow as u64;
            self.dropped_bytes += overflow as u64;
            self.truncation_events += 1;
            return true;
        }
        false
    }

    pub fn read_from(&self, cursor: OutputCursor) -> BufferedRead {
        let mut c = cursor.0;
        let mut truncated = false;
        if c < self.start {
            c = self.start;
            truncated = true;
        }
        if c > self.end {
            c = self.end;
        }
        let offset = (c - self.start) as usize;
        let data = self.data[offset..].to_vec();
        BufferedRead {
            data,
            cursor: OutputCursor(self.end),
            truncated,
        }
    }

    pub fn dropped_bytes(&self) -> u64 {
        self.dropped_bytes
    }

    pub fn truncation_events(&self) -> u64 {
        self.truncation_events
    }

    pub fn retained_len(&self) -> usize {
        self.data.len()
    }

    pub fn end_cursor(&self) -> OutputCursor {
        OutputCursor(self.end)
    }

    /// Snapshot for diagnostics / Status (avoids dead_code on helpers).
    pub fn stats(&self) -> BufferStats {
        BufferStats {
            retained_bytes: self.retained_len(),
            end: self.end_cursor(),
            dropped_bytes: self.dropped_bytes(),
            truncation_events: self.truncation_events(),
        }
    }
}

/// Per-session output buffer diagnostics.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct BufferStats {
    pub retained_bytes: usize,
    pub end: OutputCursor,
    pub dropped_bytes: u64,
    pub truncation_events: u64,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn drop_oldest_and_report_truncation() {
        let mut buf = SessionOutputBuffer::new(8);
        assert!(!buf.append(b"abcdefgh")); // exact capacity
        assert_eq!(buf.retained_len(), 8);
        assert!(!buf.append(b"")); // empty no-op

        let truncated = buf.append(b"IJ"); // 2 bytes over → drop "ab"
        assert!(truncated);
        assert_eq!(buf.retained_len(), 8);
        assert_eq!(buf.dropped_bytes(), 2);
        assert_eq!(buf.truncation_events(), 1);

        // Cursor still at 0 is behind the window.
        let r = buf.read_from(OutputCursor(0));
        assert!(r.truncated);
        assert_eq!(&r.data[..], b"cdefghIJ");
        assert_eq!(r.cursor.as_u64(), 10);
    }

    #[test]
    fn cursor_ahead_of_end_clamps() {
        let mut buf = SessionOutputBuffer::new(64);
        buf.append(b"hi");
        let r = buf.read_from(OutputCursor(100));
        assert!(!r.truncated);
        assert!(r.data.is_empty());
        assert_eq!(r.cursor.as_u64(), 2);
    }
}
