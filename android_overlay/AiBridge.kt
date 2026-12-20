package io.github.connormkelly48netizen.ark_survival

import android.app.ActivityManager
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class AiBridge(private val context: Context, messenger: BinaryMessenger) {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val busy = AtomicBoolean(false)
    private val cancelled = AtomicBoolean(false)
    private val loaded = try { System.loadLibrary("ark_ai"); true } catch (_: UnsatisfiedLinkError) { false }
    private external fun nativeReset()
    private external fun nativeCancel()
    private external fun nativeGenerate(path: ByteArray, prompt: ByteArray, tokens: Int, threads: Int): ByteArray

    init {
        MethodChannel(messenger,"ark/ai").setMethodCallHandler { call,result ->
            when(call.method) {
                "status" -> {
                    val manager=context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    val mem=ActivityManager.MemoryInfo()
                    manager.getMemoryInfo(mem)
                    result.success(mapOf("available" to loaded,"busy" to busy.get(),"ramBytes" to mem.totalMem,"availableRamBytes" to mem.availMem,"lowMemory" to mem.lowMemory,"freeBytes" to StatFs(context.filesDir.path).availableBytes))
                }
                "cancel" -> {
                    cancelled.set(true)
                    if(loaded && busy.get())nativeCancel()
                    result.success(null)
                }
                "generate" -> {
                    if(!loaded){result.error("ai","Native engine is unavailable on this device.",null);return@setMethodCallHandler}
                    if(!busy.compareAndSet(false,true)){result.error("ai","Generation is already running.",null);return@setMethodCallHandler}
                    cancelled.set(false)
                    nativeReset()
                    val prompt=call.argument<String>("prompt") ?: ""
                    val limit=(call.argument<Int>("tokens") ?: 192).coerceIn(32,320)
                    val threads=(call.argument<Int>("threads") ?: 2).coerceIn(1,4)
                    worker.execute {
                        try {
                            val manager=context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                            val mem=ActivityManager.MemoryInfo();manager.getMemoryInfo(mem)
                            require(!mem.lowMemory && mem.availMem >= 900L*1024*1024) { "Insufficient available memory. Close other apps and try again." }
                            val file=File(context.getDir("flutter",Context.MODE_PRIVATE),"ark-ai/model.gguf").canonicalFile
                            require(file.isFile && file.length() in 400000000L..600000000L) { "Install the supported model first." }
                            require(prompt.isNotBlank() && prompt.toByteArray(Charsets.UTF_8).size<=14000) { "Prompt exceeds limit." }
                            if(cancelled.get())error("Generation cancelled.")
                            val out=nativeGenerate(file.path.toByteArray(Charsets.UTF_8),prompt.toByteArray(Charsets.UTF_8),limit,threads)
                            if(cancelled.get())error("Generation cancelled.")
                            val answer=out.toString(Charsets.UTF_8).trim()
                            main.post { result.success(answer) }
                        } catch(e:Exception) {
                            main.post { result.error("ai",e.message ?: "Local generation failed.",null) }
                        } finally { busy.set(false) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    fun stop() { if (loaded && busy.get()) { cancelled.set(true);nativeCancel() } }
}
