package com.finesoldatik.anishka

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.os.Build
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "anishka/sources")
            .setMethodCallHandler { call, result ->
                if (call.method != "workerPath") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val worker = File(applicationInfo.nativeLibraryDir, "libanishka_source_worker.so")
                result.success(worker.takeIf { it.isFile && it.canExecute() }?.absolutePath)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "anishka/directories")
            .setMethodCallHandler { call, result ->
                if (call.method != "openDirectory") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val path = call.argument<String>("path")
                        ?: throw IllegalArgumentException("Missing folder path")
                    result.success(openDirectory(path))
                } catch (error: Exception) {
                    result.error("open_directory", error.message, null)
                }
            }
    }

    private fun openDirectory(path: String): Boolean {
        val folder = File(path).canonicalFile
        val root = filesDir.canonicalFile
        val relative = folder.relativeTo(root).invariantSeparatorsPath
        require(AppDocumentsProvider.isAppFolder(relative)) {
            "Folder is outside app documents"
        }
        val documentId = if (relative.isEmpty()) AppDocumentsProvider.ROOT_ID
            else "${AppDocumentsProvider.ROOT_ID}/$relative"
        if (!folder.isDirectory && !folder.mkdirs()) return false
        val authority = "$packageName.documents"
        val treeUri = DocumentsContract.buildTreeDocumentUri(authority, documentId)
        val uri = DocumentsContract.buildDocumentUriUsingTree(treeUri, documentId)
        val view = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, DocumentsContract.Document.MIME_TYPE_DIR)
            clipData = ClipData.newRawUri("анишка", treeUri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                Intent.FLAG_GRANT_PREFIX_URI_PERMISSION)
        }
        try {
            startActivity(view)
            return true
        } catch (_: ActivityNotFoundException) {
            // Some file managers only expose the system document-tree picker.
        }
        val picker = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                putExtra(DocumentsContract.EXTRA_INITIAL_URI, uri)
            }
        }
        return try {
            startActivity(picker)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
