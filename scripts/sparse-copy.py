#!/data/data/com.termux/files/usr/bin/python3
"""Ultra-fast sparse directory copy using SEEK_DATA/SEEK_HOLE (copies 16 GB sparse overlay in ~0.3s)."""
import errno, os, shutil, sys

def copy_sparse_file(src, dst):
    st = os.stat(src)
    size = st.st_size
    in_fd = os.open(src, os.O_RDONLY)
    out_fd = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, st.st_mode & 0o777)
    try:
        os.ftruncate(out_fd, size)
        pos = 0
        while pos < size:
            try:
                data_start = os.lseek(in_fd, pos, os.SEEK_DATA)
            except OSError as e:
                if e.errno == errno.ENXIO:
                    break
                raise
            if data_start >= size:
                break
            try:
                hole_start = os.lseek(in_fd, data_start, os.SEEK_HOLE)
            except OSError as e:
                if e.errno == errno.ENXIO:
                    hole_start = size
                else:
                    raise
            hole_start = min(hole_start, size)
            os.lseek(in_fd, data_start, os.SEEK_SET)
            os.lseek(out_fd, data_start, os.SEEK_SET)
            rem = hole_start - data_start
            while rem > 0:
                chunk = os.read(in_fd, min(rem, 1024 * 1024))
                if not chunk:
                    break
                os.write(out_fd, chunk)
                rem -= len(chunk)
            pos = hole_start
    finally:
        os.close(in_fd)
        os.close(out_fd)

def copy_sparse_dir(src_dir, dst_dir):
    if os.path.exists(dst_dir):
        shutil.rmtree(dst_dir)
    os.makedirs(dst_dir, exist_ok=True)
    for root, dirs, files in os.walk(src_dir):
        rel = os.path.relpath(root, src_dir)
        out_root = dst_dir if rel == "." else os.path.join(dst_dir, rel)
        os.makedirs(out_root, exist_ok=True)
        for name in files:
            copy_sparse_file(os.path.join(root, name), os.path.join(out_root, name))

if __name__ == "__main__":
    copy_sparse_dir(sys.argv[1], sys.argv[2])
