package com.sks.sks_management

import org.apache.commons.compress.compressors.bzip2.BZip2CompressorInputStream
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.io.RandomAccessFile
import java.util.Arrays

/**
 * Streaming, bounded-memory BSDIFF40 patcher for reconstructing signed
 * split-ABI Android APKs on-device from [oldApkFile] + [patchFile].
 */
object BsdiffPatcher {
    private const val HEADER_SIZE = 32
    private const val MAX_APK_BYTES = 300L * 1024L * 1024L
    private const val CHUNK_SIZE = 65536
    private val MAGIC = "BSDIFF40".toByteArray(Charsets.US_ASCII)

    internal fun readOfft(buf: ByteArray, offset: Int): Long {
        var y: Long = (buf[offset + 7].toInt() and 0x7F).toLong()
        for (i in 6 downTo 0) {
            y = (y shl 8) or (buf[offset + i].toInt() and 0xFF).toLong()
        }
        if ((buf[offset + 7].toInt() and 0x80) != 0) {
            y = -y
        }
        return y
    }

    private fun readFully(stream: InputStream, buf: ByteArray, len: Int) {
        var total = 0
        while (total < len) {
            val read = stream.read(buf, total, len - total)
            if (read <= 0) {
                throw IllegalStateException("Unexpected EOF while reading delta patch stream.")
            }
            total += read
        }
    }

    fun applyPatch(oldApkFile: File, patchFile: File, outApkFile: File) {
        require(oldApkFile.exists()) { "Installed base APK not found." }
        require(patchFile.exists()) { "Delta patch file not found." }

        val patchLength = patchFile.length()
        require(patchLength >= HEADER_SIZE) { "Delta patch header is too short." }

        val header = ByteArray(HEADER_SIZE)
        RandomAccessFile(patchFile, "r").use { raf ->
            raf.readFully(header)
        }

        for (i in MAGIC.indices) {
            if (header[i] != MAGIC[i]) {
                throw IllegalArgumentException("Invalid delta patch format (expected BSDIFF40).")
            }
        }

        val ctrlLen = readOfft(header, 8)
        val dataLen = readOfft(header, 16)
        val newSize = readOfft(header, 24)
        require(ctrlLen >= 0 && dataLen >= 0 && newSize in 1..MAX_APK_BYTES) {
            "Invalid delta patch header lengths."
        }

        val diffOffset = HEADER_SIZE.toLong() + ctrlLen
        val extraOffset = diffOffset + dataLen
        require(extraOffset <= patchLength) {
            "Corrupt delta patch file: stream offsets exceed file size."
        }
        val extraLen = patchLength - extraOffset

        val parentDir = outApkFile.parentFile
        if (parentDir != null && !parentDir.exists()) {
            parentDir.mkdirs()
        }
        val tempOut = File(outApkFile.absolutePath + ".patching")
        if (tempOut.exists()) {
            tempOut.delete()
        }

        val ctrlStream = BZip2CompressorInputStream(
            BufferedInputStream(RafSliceInputStream(patchFile, HEADER_SIZE.toLong(), ctrlLen), 16384),
            false
        )
        val diffStream = BZip2CompressorInputStream(
            BufferedInputStream(RafSliceInputStream(patchFile, diffOffset, dataLen), 65536),
            false
        )
        val extraStream = BZip2CompressorInputStream(
            BufferedInputStream(RafSliceInputStream(patchFile, extraOffset, extraLen), 65536),
            false
        )

        val oldSize = oldApkFile.length()
        RandomAccessFile(oldApkFile, "r").use { oldRaf ->
            BufferedOutputStream(FileOutputStream(tempOut), 65536).use { outStream ->
                ctrlStream.use { cIn ->
                    diffStream.use { dIn ->
                        extraStream.use { eIn ->
                            val ctrlBuf = ByteArray(24)
                            val diffBuf = ByteArray(CHUNK_SIZE)
                            val oldBuf = ByteArray(CHUNK_SIZE)
                            val extraBuf = ByteArray(CHUNK_SIZE)

                            var oldPos = 0L
                            var newPos = 0L

                            while (newPos < newSize) {
                                readFully(cIn, ctrlBuf, 24)
                                val addCount = readOfft(ctrlBuf, 0)
                                val copyCount = readOfft(ctrlBuf, 8)
                                val seekStep = readOfft(ctrlBuf, 16)

                                if (addCount < 0 || copyCount < 0 || newPos + addCount + copyCount > newSize) {
                                    throw IllegalStateException("Corrupt control instruction in delta patch.")
                                }

                                var remAdd = addCount
                                while (remAdd > 0) {
                                    val chunk = minOf(remAdd, CHUNK_SIZE.toLong()).toInt()
                                    readFully(dIn, diffBuf, chunk)

                                    val validStart = maxOf(0L, oldPos)
                                    val validEnd = minOf(oldSize, oldPos + chunk)
                                    if (validStart > oldPos || validEnd < oldPos + chunk) {
                                        Arrays.fill(oldBuf, 0, chunk, 0.toByte())
                                    }
                                    if (validEnd > validStart) {
                                        oldRaf.seek(validStart)
                                        val dstOff = (validStart - oldPos).toInt()
                                        val toRead = (validEnd - validStart).toInt()
                                        oldRaf.readFully(oldBuf, dstOff, toRead)
                                    }

                                    for (i in 0 until chunk) {
                                        diffBuf[i] = ((diffBuf[i].toInt() and 0xFF) + (oldBuf[i].toInt() and 0xFF)).toByte()
                                    }
                                    outStream.write(diffBuf, 0, chunk)
                                    oldPos += chunk
                                    newPos += chunk
                                    remAdd -= chunk
                                }

                                var remCopy = copyCount
                                while (remCopy > 0) {
                                    val chunk = minOf(remCopy, CHUNK_SIZE.toLong()).toInt()
                                    readFully(eIn, extraBuf, chunk)
                                    outStream.write(extraBuf, 0, chunk)
                                    newPos += chunk
                                    remCopy -= chunk
                                }

                                oldPos += seekStep
                            }
                        }
                    }
                }
                outStream.flush()
            }
        }

        if (tempOut.length() != newSize) {
            tempOut.delete()
            throw IllegalStateException("Patched APK size mismatch (${tempOut.length()} vs $newSize).")
        }
        if (outApkFile.exists()) {
            outApkFile.delete()
        }
        if (!tempOut.renameTo(outApkFile)) {
            tempOut.delete()
            throw IllegalStateException("Failed to finalize reconstructed APK file.")
        }
    }

    private class RafSliceInputStream(
        file: File,
        startOffset: Long,
        length: Long,
    ) : InputStream() {
        private val raf = RandomAccessFile(file, "r")
        private var remaining = length

        init {
            raf.seek(startOffset)
        }

        override fun read(): Int {
            if (remaining <= 0) return -1
            val b = raf.read()
            if (b != -1) remaining--
            return b
        }

        override fun read(b: ByteArray, off: Int, len: Int): Int {
            if (remaining <= 0) return -1
            val capped = minOf(len.toLong(), remaining).toInt()
            val n = raf.read(b, off, capped)
            if (n > 0) remaining -= n
            return n
        }

        override fun close() {
            raf.close()
        }
    }
}
