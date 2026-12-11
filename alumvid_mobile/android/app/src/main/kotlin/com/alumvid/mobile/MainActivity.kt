package com.alumvid.mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build
import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var report: ByteArray? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel("alumvid_operaciones", "Avisos operativos de AlumVid", NotificationManager.IMPORTANCE_HIGH)
            channel.description = "Entregas, incidencias, recepciones, autorizaciones y stock bajo"
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.alumvid.mobile/reports")
            .setMethodCallHandler { call, result ->
                if (call.method != "save") { result.notImplemented(); return@setMethodCallHandler }
                if (pending != null) { result.error("BUSY", "Ya hay una exportacion abierta", null); return@setMethodCallHandler }
                val data = call.argument<ByteArray>("bytes")
                val name = call.argument<String>("name")
                val mime = call.argument<String>("mime")
                if (data == null || name == null || mime == null || data.size > 20 * 1024 * 1024) {
                    result.error("INVALID", "Reporte invalido", null); return@setMethodCallHandler
                }
                pending = result; report = data
                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE); type = mime
                        putExtra(Intent.EXTRA_TITLE, name)
                    }
                    startActivityForResult(intent, 701)
                } catch (e: Exception) {
                    pending = null; report = null; result.error("SAVE", "No se pudo abrir el selector de archivos", null)
                }
            }
    }
    @Deprecated("Android activity result compatibility with FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 701) return
        val result = pending ?: return
        val bytes = report
        pending = null; report = null
        if (resultCode != Activity.RESULT_OK || data?.data == null || bytes == null) { result.success(null); return }
        try {
            val stream = contentResolver.openOutputStream(data.data!!) ?: throw IllegalStateException()
            stream.use { it.write(bytes) }
            result.success("Reporte guardado")
        } catch (e: Exception) { result.error("SAVE", "No se pudo guardar el reporte", null) }
    }
}
