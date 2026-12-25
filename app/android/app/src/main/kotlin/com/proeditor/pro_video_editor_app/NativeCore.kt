package com.proeditor.pro_video_editor_app

object NativeCore {
    init {
        System.loadLibrary("pro_video_core")
    }

    @JvmStatic
    external fun nativeGovernorNew(tier: Int): Long

    @JvmStatic
    external fun nativeGovernorFree(ptr: Long)

    @JvmStatic
    external fun nativeGovernorTryAllocate(ptr: Long, bytes: Long): Int

    @JvmStatic
    external fun nativeGovernorRelease(ptr: Long, bytes: Long)

    @JvmStatic
    external fun nativeGovernorLiveBytes(ptr: Long): Long

    @JvmStatic
    external fun nativePoolNew(capacity: Int, slotBytes: Long): Long

    @JvmStatic
    external fun nativePoolFree(ptr: Long)

    @JvmStatic
    external fun nativePoolAcquire(ptr: Long): Long

    @JvmStatic
    external fun nativePoolRelease(ptr: Long, handle: Long): Int

    @JvmStatic
    external fun nativePoolUsed(ptr: Long): Int

    @JvmStatic
    external fun nativePoolCapacity(ptr: Long): Int

    @JvmStatic
    external fun nativePoolTotalBytes(ptr: Long): Long

    @JvmStatic
    external fun nativePoolSlotBytes(ptr: Long): Long
}
