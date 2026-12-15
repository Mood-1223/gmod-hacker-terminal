"""Parse the GMAD v3 index without extracting any archive paths."""
import hashlib
import lzma
import re
import struct
import zlib

ALLOWED = {"models": {".mdl", ".vvd", ".vtx", ".phy", ".ani"},
           "materials": {".vmt", ".vtf", ".png", ".jpg"},
           "sound": {".mp3", ".wav", ".ogg"}}


def materialize(source, target, limit):
    """SteamCMD returns legacy Workshop items in an LZMA wrapper."""
    with source.open("rb") as src, target.open("xb") as dst:
        compressed = src.read(4) != b"GMAD"
        src.seek(0)
        decoder = lzma.LZMADecompressor(format=lzma.FORMAT_ALONE, memlimit=128 << 20) if compressed else None
        size = 0
        while True:
            data = src.read(262144) if not decoder or decoder.needs_input else b""
            if decoder:
                if decoder.needs_input and not data:
                    raise ValueError("压缩的 GMA 不完整")
                try:
                    data = decoder.decompress(data, max_length=1048576)
                except lzma.LZMAError as exc:
                    raise ValueError("不支持的 GMA 压缩格式") from exc
            elif not data:
                break
            size += len(data)
            if size > limit:
                raise ValueError("GMA 解包后超出磁盘预算")
            dst.write(data)
            if decoder and decoder.eof:
                footer = decoder.unused_data + src.read(9)
                if footer and footer != struct.pack("<II", size, 0xBEEFCACE):
                    raise ValueError("压缩包尾部异常")
                break
        return size


def inspect(path):
    digest = hashlib.sha256()
    crc = 0
    with path.open("rb") as stream:
        def read(n):
            nonlocal crc
            data = stream.read(n)
            if len(data) != n:
                raise ValueError("GMA 数据截断")
            crc = zlib.crc32(data, crc)
            digest.update(data)
            return data

        def string(limit):
            buf = bytearray()
            for _ in range(limit + 1):
                c = read(1)
                if c == b"\0":
                    return bytes(buf)
                buf.extend(c)
            raise ValueError("GMA 字段过长")

        if read(5) != b"GMAD\x03":
            raise ValueError("只支持未压缩的 GMA v3")
        read(16)
        if string(256):
            raise ValueError("发现额外内容要求，需要人工审核")
        for _ in range(3):
            string(65536)
        read(4)
        files = {}
        while True:
            index, = struct.unpack("<I", read(4))
            if not index:
                break
            if index != len(files)+1 or index > 12000:
                raise ValueError("GMA 文件索引无效或超过限制")
            name = string(240).decode("utf-8").replace("\\", "/")
            parts = name.split("/")
            suffix = "." + parts[-1].split(".")[-1].lower()
            if (len(parts) < 2 or any(not p or p.startswith(".") or p.endswith((" ", ".")) for p in parts)
                    or not re.fullmatch(r"[\w./ ()+@-]+", name)
                    or suffix not in ALLOWED.get(parts[0].lower(), set())):
                raise ValueError("包内含脚本、非白名单路径或其他未知资源，未安装")
            key = name.casefold()
            if key in files:
                raise ValueError("GMA 内部路径冲突")
            length, checksum = struct.unpack("<qI", read(12))
            if length < 0:
                raise ValueError("无效文件长度")
            files[key] = length, checksum
        if not files:
            raise ValueError("空 GMA")
        for length, checksum in files.values():
            actual = 0
            while length:
                block = read(min(length, 1024 * 1024))
                actual = zlib.crc32(block, actual)
                length -= len(block)
            if checksum and actual != checksum:
                raise ValueError("GMA 内部文件校验失败")
        footer = stream.read(4)
        if len(footer) != 4 or struct.unpack("<I", footer)[0] not in (0, crc) or stream.read(1):
            raise ValueError("GMA 尾部校验失败")
        digest.update(footer)
        return digest.hexdigest(), list(files)
