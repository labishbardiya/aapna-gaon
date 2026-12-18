import Flutter
import UIKit
import FirebaseCore
import FirebaseMessaging
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var following = Set<String>()
  private var subscribed = Set<String>()
  private var ready = false

  func followIssues(_ topics: [String]) {
    following.formUnion(topics.filter { $0.range(of: "^gi_[0-9a-f]{64}$", options: .regularExpression) != nil })
    guard ready else { return }
    for topic in following.subtracting(subscribed) {
      subscribed.insert(topic)
      Messaging.messaging().subscribe(toTopic: topic) { error in
        if error != nil { DispatchQueue.main.async { self.subscribed.remove(topic) } }
      }
    }
  }

  func enableBloodPush(_ config: [String:String]) -> Bool {
    guard let id = config["appId"], id.hasPrefix("1:601102324416:ios:"),
          let key = config["apiKey"], key.hasPrefix("AIza") else { return false }
    if FirebaseApp.app() == nil {
      let options = FirebaseOptions(googleAppID: id, gcmSenderID: "601102324416")
      options.apiKey = key
      options.projectID = "aapno-gaon-push-152467ab"
      FirebaseApp.configure(options: options)
    }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
      if granted { DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() } }
    }
    return true
  }

  override func application(_ application: UIApplication,
                            didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
    guard FirebaseApp.app() != nil else { return }
    let messaging = Messaging.messaging()
    messaging.apnsToken = deviceToken
    messaging.token { token, _ in
      if token != nil {
        messaging.subscribe(toTopic: "gaon_blood_v1")
        DispatchQueue.main.async {
          self.ready = true
          self.followIssues([])
        }
      }
    }
  }

  override func userNotificationCenter(_ center: UNUserNotificationCenter,
       didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
    if let route = response.notification.request.content.userInfo["route"] as? String,
       route == "blood" || route.hasPrefix("AG-") {
      NotificationCenter.default.post(name: Notification.Name("GaonPushTap"), object: route)
      completionHandler()
      return
    }
    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
