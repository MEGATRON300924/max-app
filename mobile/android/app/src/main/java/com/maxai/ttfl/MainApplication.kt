package com.maxai.ttfl

import android.app.Application
import com.facebook.react.PackageList
import com.facebook.react.ReactApplication
import com.maxai.ttfl.notifications.MaxNotificationPackage
import com.facebook.react.ReactHost
import com.facebook.react.ReactNativeApplicationEntryPoint.loadReactNative
import com.facebook.react.defaults.DefaultReactHost.getDefaultReactHost

class MainApplication : Application(), ReactApplication {
  override val reactHost: ReactHost by lazy {
    val packages = PackageList(this).packages.apply {
      add(MaxNotificationPackage())
    }
    getDefaultReactHost(
      context = applicationContext,
      packageList = packages,
    )
  }

  override fun onCreate() {
    super.onCreate()
    loadReactNative(this)
  }
}
