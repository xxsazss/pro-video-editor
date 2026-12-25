package com.proeditor.pro_video_editor_app

import java.io.Closeable
import java.util.concurrent.atomic.AtomicBoolean

interface FrameAccountant {
    val slotBytes: Long
    val poolTotalBytes: Long
    fun acquireFrame(): Long
    fun releaseFrame(handle: Long)
    fun liveBytes(): Long
    fun usedSlots(): Int
}

class FrameLease(
    private val accountant: FrameAccountant,
    val handle: Long
) : Closeable {
    private val closed = AtomicBoolean(false)

    override fun close() {
        if (closed.compareAndSet(false, true)) {
            accountant.releaseFrame(handle)
        }
    }
}

class PooledFrameSession(private val accountant: FrameAccountant) {
    fun <T> withFrame(work: () -> T): T? {
        val handle = accountant.acquireFrame()
        if (handle < 0) return null
        return FrameLease(accountant, handle).use { work() }
    }
}

class NativeFrameAccountant private constructor(
    private val governorPtr: Long,
    private val poolPtr: Long,
    override val slotBytes: Long
) : FrameAccountant {
    private var closed = false

    override val poolTotalBytes: Long
        get() = synchronized(this) { NativeCore.nativePoolTotalBytes(poolPtr) }

    override fun acquireFrame(): Long {
        synchronized(this) {
            if (closed) return -1
            if (NativeCore.nativeGovernorTryAllocate(governorPtr, slotBytes) != 1) return -1
            val handle = NativeCore.nativePoolAcquire(poolPtr)
            if (handle < 0) {
                NativeCore.nativeGovernorRelease(governorPtr, slotBytes)
                return -1
            }
            return handle
        }
    }

    override fun releaseFrame(handle: Long) {
        synchronized(this) {
            if (closed) return
            val released = NativeCore.nativePoolRelease(poolPtr, handle)
            if (released == 1) {
                NativeCore.nativeGovernorRelease(governorPtr, slotBytes)
            }
        }
    }

    override fun liveBytes(): Long {
        synchronized(this) {
            if (closed) return 0
            return NativeCore.nativeGovernorLiveBytes(governorPtr)
        }
    }

    override fun usedSlots(): Int {
        synchronized(this) {
            if (closed) return 0
            return NativeCore.nativePoolUsed(poolPtr)
        }
    }

    fun close() {
        synchronized(this) {
            if (closed) return
            closed = true
            NativeCore.nativePoolFree(poolPtr)
            NativeCore.nativeGovernorFree(governorPtr)
        }
    }

    companion object {
        fun create(tier: Int, poolCapacity: Int, slotBytes: Long): NativeFrameAccountant {
            val governor = NativeCore.nativeGovernorNew(tier)
            check(governor != 0L) { "native governor allocation failed" }
            val pool = NativeCore.nativePoolNew(poolCapacity, slotBytes)
            if (pool == 0L) {
                NativeCore.nativeGovernorFree(governor)
                error("native frame pool allocation failed")
            }
            return NativeFrameAccountant(governor, pool, slotBytes)
        }
    }
}
