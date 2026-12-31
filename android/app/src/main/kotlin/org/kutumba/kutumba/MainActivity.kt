package org.kutumba.kutumba

import android.app.Activity
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import com.googlecode.tesseract.android.TessBaseAPI
import java.io.File
import android.content.Intent
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kutumba/trial")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "directory" -> result.success(noBackupFilesDir.absolutePath)
                        "readScreenshot" -> recognize(call.arguments as ByteArray, result)
                        "chooseScreenshot" -> chooseLocalDocument(null, result, true, call.arguments == "screenshots")
                        "exportBackup", "importBackup" -> {
                            val bytes = if (call.method == "exportBackup") call.arguments as ByteArray else null
                            chooseLocalDocument(bytes, result)
                        }
                        "seal", "open" -> result.success(protect(call.arguments as ByteArray, call.method == "seal"))
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("storage", "Device protection unavailable", null)
                }
            }
    }

    private fun recognize(jpeg: ByteArray, result: MethodChannel.Result) {
        require(jpeg.size <= 460000)
        Thread {
            try {
                val base = File(noBackupFilesDir, "english")
                val model = File(base, "tessdata/eng.traineddata")
                synchronized(MainActivity::class.java) {
                    if (model.length() != 4113088L) {
                        check(model.parentFile!!.isDirectory || model.parentFile!!.mkdirs())
                        val temp = File(model.parentFile, "english.tmp")
                        assets.open("tessdata/eng.traineddata").use { source ->
                            temp.outputStream().use { source.copyTo(it) }
                        }
                        check(temp.length() == 4113088L && temp.renameTo(model))
                    }
                }
                val bitmap = requireNotNull(BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size))
                val tess = TessBaseAPI()
                val answer = try {
                    check(tess.init(base.absolutePath, "eng"))
                    tess.setPageSegMode(TessBaseAPI.PageSegMode.PSM_SINGLE_BLOCK)
                    tess.setImage(bitmap)
                    val text = tess.getUTF8Text().orEmpty()
                    // A low overall confidence must not populate financial values.
                    mapOf("text" to text.take(16000), "confidence" to tess.meanConfidence())
                } finally {
                    tess.recycle()
                    bitmap.recycle()
                }
                runOnUiThread { result.success(answer) }
            } catch (_: Exception) {
                runOnUiThread { result.error("recognition", "Could not read this crop.", null) }
            } catch (_: LinkageError) {
                runOnUiThread { result.error("recognition", "Reader unavailable.", null) }
            }
        }.start()
    }

    private var imageRequest = false
    private val requestFile = 4631
    private var pendingFile: MethodChannel.Result? = null
    private var exportBytes: ByteArray? = null

    // The same local file can arrive via device storage or the Images index.
    // Media and Downloads are read-only and available for images only.
    private fun allowedSource(uri: Uri, image: Boolean): Boolean {
        if (uri.scheme != "content") return false
        if (uri.authority == "com.android.externalstorage.documents") return true
        if (!image) return false
        if (uri.authority == "media") {
            // Local MediaStore files only. A /picker/ URI could point to cloud media.
            return Regex("/(external|external_primary|[0-9a-fA-F]{4}-[0-9a-fA-F]{4})/images/media/[0-9]+")
                .matches(uri.path.orEmpty())
        }
        val path = uri.pathSegments
        if (path.size != 2 || path[0] != "document") return false
        return when (uri.authority) {
            "com.android.providers.media.documents" -> Regex("image:[0-9]+").matches(path[1])
            "com.android.providers.downloads.documents" -> Regex("(msf:)?[0-9]+|raw:/storage/[^/]+/.+").matches(path[1])
            else -> false
        }
    }

    private fun chooseLocalDocument(
        bytes: ByteArray?, result: MethodChannel.Result, image: Boolean = false,
        screenshots: Boolean = false
    ) {
        check(pendingFile == null)
        val intent = Intent(if (bytes == null) Intent.ACTION_OPEN_DOCUMENT else Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .putExtra(Intent.EXTRA_LOCAL_ONLY, true)
        intent.type = if (image) "image/*" else if (bytes == null) "*/*" else "application/octet-stream"
        if (image && screenshots && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            intent.putExtra(DocumentsContract.EXTRA_INITIAL_URI,
                DocumentsContract.buildDocumentUri(
                    "com.android.externalstorage.documents", "primary:Pictures/Screenshots"
                )
            )
        }
        if (bytes != null) {
            val id = java.util.UUID.randomUUID().toString().take(8)
            intent.putExtra(Intent.EXTRA_TITLE, "Kutumba-${System.currentTimeMillis()}-$id.kutumba")
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, requestFile)
        exportBytes = bytes
        imageRequest = image
        pendingFile = result
    }

    @Deprecated("FlutterActivity dispatches document picker results here")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != requestFile) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingFile ?: return
        val bytes = exportBytes
        val isImage = imageRequest
        val limit = if (isImage) 12000000 else 8001024
        imageRequest = false
        pendingFile = null
        exportBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        if (!allowedSource(uri, isImage && bytes == null)) {
            result.error("local", "Choose a USB drive or local device storage.", null)
            return
        }
        Thread {
            try {
                if (bytes != null) {
                    requireNotNull(contentResolver.openOutputStream(uri, "w")).use { it.write(bytes) }
                    runOnUiThread { result.success(true) }
                } else {
                    val out = java.io.ByteArrayOutputStream()
                    requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                        val buffer = ByteArray(16384)
                        while (true) {
                            val n = input.read(buffer)
                            if (n < 0) break
                            if (out.size() + n > limit) {
                                runOnUiThread {
                                    result.error(if (isImage) "large" else "file", "File exceeds the trial limit.", null)
                                }
                                return@Thread
                            }
                            out.write(buffer, 0, n)
                        }
                    }
                    val opened = out.toByteArray()
                    runOnUiThread {
                        if (opened.isEmpty()) result.error("file", "Empty file.", null)
                        else result.success(opened)
                    }
                }
            } catch (_: Exception) {
                runOnUiThread { result.error("file", "Cannot access the local file.", null) }
            }
        }.start()
    }

    private fun protect(input: ByteArray, sealing: Boolean): ByteArray {
        val alias = "kutumba.trial.v2"
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val key = store.getKey(alias, null) as? SecretKey ?: run {
            check(sealing && !store.containsAlias(alias))
            val spec = KeyGenParameterSpec.Builder(alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
            KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
                init(spec)
            }.generateKey()
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        if (sealing) {
            cipher.init(Cipher.ENCRYPT_MODE, key)
            check(cipher.iv.size == 12)
            return cipher.iv + cipher.doFinal(input)
        }
        require(input.size >= 28)
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, input, 0, 12))
        return cipher.doFinal(input, 12, input.size - 12)
    }
}
