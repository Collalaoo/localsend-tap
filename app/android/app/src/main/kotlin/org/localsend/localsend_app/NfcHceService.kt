package org.localsend.localsend_app

import android.content.Context
import android.content.Intent
import android.nfc.cardemulation.HostApduService
import android.os.Bundle

/**
 * Emulates an ISO-DEP card that exposes the LocalSend device descriptor.
 *
 * The descriptor is written by the Flutter side through the
 * "org.localsend.localsend_app/nfc" method channel and is read by another
 * LocalSend instance in NFC reader mode. Files are never sent over NFC.
 */
class NfcHceService : HostApduService() {
    companion object {
        const val PREFS = "nfc_tap"
        const val KEY_PAYLOAD = "payload"
        const val ACTION_TOUCHED = "org.localsend.localsend_app.HCE_TOUCHED"
        const val CHUNK = 240

        private val STATUS_OK = byteArrayOf(0x90.toByte(), 0x00)
        private val STATUS_NOT_FOUND = byteArrayOf(0x6A.toByte(), 0x82.toByte())
        private val SELECT_AID = byteArrayOf(
            0x00, 0xA4.toByte(), 0x04, 0x00, 0x0A,
            0xF0.toByte(),
            'L'.code.toByte(), 'O'.code.toByte(), 'C'.code.toByte(), 'A'.code.toByte(), 'L'.code.toByte(),
            'S'.code.toByte(), 'E'.code.toByte(), 'N'.code.toByte(), 'D'.code.toByte(),
            0x00,
        )
    }

    private var lastTouchAt = 0L

    override fun processCommandApdu(commandApdu: ByteArray?, extras: Bundle?): ByteArray {
        val payload = getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_PAYLOAD, null)
            ?: return STATUS_NOT_FOUND
        if (commandApdu == null || commandApdu.size < 4) {
            return STATUS_NOT_FOUND
        }

        // Notify the foreground UI that a reader touched this device.
        val now = System.currentTimeMillis()
        if (now - lastTouchAt > 1000) {
            lastTouchAt = now
            sendBroadcast(Intent(ACTION_TOUCHED).setPackage(packageName))
        }

        return when {
            commandApdu[0] == 0x00.toByte() && commandApdu[1] == 0xA4.toByte() -> STATUS_OK
            commandApdu[0] == 0x00.toByte() && commandApdu[1] == 0xCA.toByte() -> {
                val bytes = payload.toByteArray(Charsets.UTF_8)
                val start = (commandApdu[2].toInt() and 0xFF) * CHUNK
                if (start >= bytes.size) {
                    STATUS_NOT_FOUND
                } else {
                    bytes.copyOfRange(start, minOf(start + CHUNK, bytes.size)) + STATUS_OK
                }
            }
            else -> STATUS_NOT_FOUND
        }
    }

    override fun onDeactivated(reason: Int) {
        lastTouchAt = 0L
    }
}
