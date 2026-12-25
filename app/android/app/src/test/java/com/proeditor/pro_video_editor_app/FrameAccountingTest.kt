package com.proeditor.pro_video_editor_app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FakeAccountant(
    override val slotBytes: Long,
    private val capacity: Int,
    private val budgetBytes: Long
) : FrameAccountant {
    private var live: Long = 0
    private var nextHandle: Long = 1
    private val active = mutableSetOf<Long>()
    var peakLive: Long = 0
    var grants: Long = 0
    var denials: Long = 0

    override val poolTotalBytes: Long
        get() = slotBytes * capacity

    override fun acquireFrame(): Long {
        if (active.size >= capacity || live + slotBytes > budgetBytes) {
            denials += 1
            return -1
        }
        val handle = nextHandle
        nextHandle += 1
        active.add(handle)
        live += slotBytes
        grants += 1
        if (live > peakLive) peakLive = live
        return handle
    }

    override fun releaseFrame(handle: Long) {
        if (active.remove(handle)) {
            live -= slotBytes
        }
    }

    override fun liveBytes(): Long = live

    override fun usedSlots(): Int = active.size
}

class FrameAccountingTest {
    @Test
    fun framesAreRecycledAndMemoryStaysFlatOverLongClip() {
        val slot = 64L * 1024L
        val accountant = FakeAccountant(slotBytes = slot, capacity = 4, budgetBytes = 350L * 1024L * 1024L)
        val session = PooledFrameSession(accountant)
        repeat(10_000) {
            val checksum = session.withFrame { 42 }
            assertNotNull(checksum)
        }
        assertEquals(10_000L, accountant.grants)
        assertEquals(0L, accountant.denials)
        assertEquals(slot, accountant.peakLive)
        assertEquals(0L, accountant.liveBytes())
        assertEquals(0, accountant.usedSlots())
        assertEquals(4L * slot, accountant.poolTotalBytes)
    }

    @Test
    fun budgetDenialReturnsNullAndLeaksNothing() {
        val slot = 2L * 1024L * 1024L
        val accountant = FakeAccountant(slotBytes = slot, capacity = 4, budgetBytes = slot - 1)
        val session = PooledFrameSession(accountant)
        assertNull(session.withFrame { 42 })
        assertEquals(1L, accountant.denials)
        assertEquals(0L, accountant.grants)
        assertEquals(0L, accountant.liveBytes())
        assertEquals(0, accountant.usedSlots())
    }

    @Test
    fun exceptionInsideFrameStillReleasesLease() {
        val accountant = FakeAccountant(slotBytes = 4096, capacity = 2, budgetBytes = 1_000_000)
        val session = PooledFrameSession(accountant)
        var threw = false
        try {
            session.withFrame { throw IllegalStateException("decode failed") }
        } catch (_: IllegalStateException) {
            threw = true
        }
        assertTrue(threw)
        assertEquals(0L, accountant.liveBytes())
        assertEquals(0, accountant.usedSlots())
    }

    @Test
    fun doubleCloseReleasesOnce() {
        val accountant = FakeAccountant(slotBytes = 1024, capacity = 2, budgetBytes = 1_000_000)
        val handle = accountant.acquireFrame()
        assertTrue(handle >= 0)
        val lease = FrameLease(accountant, handle)
        lease.close()
        lease.close()
        assertEquals(0L, accountant.liveBytes())
        assertEquals(0, accountant.usedSlots())
    }

    @Test
    fun poolExhaustionDeniesWithoutGrowing() {
        val accountant = FakeAccountant(slotBytes = 1024, capacity = 2, budgetBytes = 1_000_000)
        val first = FrameLease(accountant, accountant.acquireFrame())
        val second = FrameLease(accountant, accountant.acquireFrame())
        assertEquals(-1L, accountant.acquireFrame())
        assertEquals(2, accountant.usedSlots())
        assertEquals(2048L, accountant.liveBytes())
        first.close()
        second.close()
        assertEquals(0L, accountant.liveBytes())
        assertEquals(0, accountant.usedSlots())
    }
}
