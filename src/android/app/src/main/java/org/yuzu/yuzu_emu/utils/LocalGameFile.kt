// SPDX-License-Identifier: GPL-3.0-or-later

package org.yuzu.yuzu_emu.utils

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.system.Os
import android.system.OsConstants
import org.yuzu.yuzu_emu.NativeLibrary
import org.yuzu.yuzu_emu.R
import org.yuzu.yuzu_emu.activities.EmulationActivity
import org.yuzu.yuzu_emu.model.Game
import java.nio.ByteBuffer
import java.nio.ByteOrder

internal object LocalGameFile {
    fun inspect(context: Context, uri: Uri): Game {
        require(uri.scheme == "content") { context.getString(R.string.game_file_invalid) }
        val extension = FileUtil.getExtension(uri)
        require(extension in Game.extensions) { context.getString(R.string.game_file_formats) }
        val descriptor = requireNotNull(context.contentResolver.openFileDescriptor(uri, "r"))
        descriptor.use {
            val fd = it.fileDescriptor
            val size = try {
                Os.lseek(fd, 0L, OsConstants.SEEK_END)
            } catch (_: android.system.ErrnoException) {
                throw IllegalArgumentException(context.getString(R.string.game_file_seek))
            }
            require(size > 0L) { context.getString(R.string.game_file_invalid) }
            if (extension == "nro") {
                val header = ByteArray(128)
                val count = Os.pread(fd, header, 0, header.size, 0L)
                val imageSize = ByteBuffer.wrap(header).order(ByteOrder.LITTLE_ENDIAN)
                    .getInt(24).toLong() and 0xffffffffL
                require(count == header.size && header.copyOfRange(16, 20).contentEquals("NRO0".toByteArray()) &&
                    imageSize in 128L..size) { context.getString(R.string.game_file_invalid) }
            }
        }
        return GameHelper.getGame(uri, false, false) ?: throw IllegalArgumentException(
            context.getString(if (extension != "nro" && !NativeLibrary.areKeysPresent())
                R.string.game_package_unreadable else R.string.game_file_invalid)
        )
    }

    fun launch(context: Context, game: Game) {
        val intent = Intent(context, EmulationActivity::class.java)
        intent.putExtras(org.yuzu.yuzu_emu.HomeNavigationDirections.actionGlobalEmulationActivity(game, true).arguments)
        context.startActivity(intent)
    }
}
