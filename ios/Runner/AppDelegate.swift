import AuthenticationServices
import AVFoundation
import Flutter
import LocalAuthentication
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let appleSignIn = AppleSignInCoordinator()
  private var appleChannel: FlutterMethodChannel?
  private let navigationVoice = NavigationVoiceCoordinator()
  private var navigationVoiceChannel: FlutterMethodChannel?
  private var biometricChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let voiceChannel = FlutterMethodChannel(
      name: "com.viax.app/navigation_voice",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    voiceChannel.setMethodCallHandler { [weak self] call, result in
      guard let voice = self?.navigationVoice else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "speak":
        guard let args = call.arguments as? [String: Any],
              let text = args["text"] as? String else {
          result(FlutterError(code: "invalid_text", message: "Texto inválido.", details: nil))
          return
        }
        voice.speak(text)
        result(nil)
      case "stop":
        voice.stop()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    navigationVoiceChannel = voiceChannel
    let biometric = FlutterMethodChannel(
      name: "com.viax.app/biometric_enrollment",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    biometric.setMethodCallHandler { call, result in
      guard call.method == "bind" || call.method == "state" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let context = LAContext()
      var error: NSError?
      guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error),
            let state = context.evaluatedPolicyDomainState else {
        result(nil)
        return
      }
      result(state.base64EncodedString())
    }
    biometricChannel = biometric
    let channel = FlutterMethodChannel(
      name: "com.viaxtechnology.viax/apple_sign_in",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "authorize" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
            let nonce = args["nonce"] as? String,
            nonce.count == 64,
            let coordinator = self?.appleSignIn else {
        result(FlutterError(code: "invalid_request", message: "Solicitud inválida.", details: nil))
        return
      }
      coordinator.authorize(nonce: nonce, result: result)
    }
    appleChannel = channel
  }
}

private final class AppleSignInCoordinator: NSObject,
  ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
  private var completion: FlutterResult?
  private var controller: ASAuthorizationController?
  private var anchor: UIWindow?

  func authorize(nonce: String, result: @escaping FlutterResult) {
    guard completion == nil else {
      result(FlutterError(code: "busy", message: "Ya hay una solicitud en curso.", details: nil))
      return
    }
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    guard let window = window else {
      result(FlutterError(code: "no_window", message: "No se pudo abrir Apple.", details: nil))
      return
    }
    anchor = window
    completion = result
    let request = ASAuthorizationAppleIDProvider().createRequest()
    request.requestedScopes = [.fullName, .email]
    request.nonce = nonce
    let authorization = ASAuthorizationController(authorizationRequests: [request])
    authorization.delegate = self
    authorization.presentationContextProvider = self
    controller = authorization
    authorization.performRequests()
  }

  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
    return anchor ?? UIWindow()
  }

  func authorizationController(
    controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization
  ) {
    guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
          let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
          let code = credential.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) }) else {
      finish(FlutterError(code: "invalid_credential", message: "Apple no devolvió credenciales.", details: nil))
      return
    }
    var response: [String: Any] = ["identity_token": token, "authorization_code": code]
    if let given = credential.fullName?.givenName { response["given"] = given }
    if let family = credential.fullName?.familyName { response["family"] = family }
    finish(response)
  }

  func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
    let cancelled = (error as? ASAuthorizationError)?.code == .canceled
    finish(FlutterError(code: cancelled ? "cancelled" : "apple_failed",
                        message: cancelled ? "Solicitud cancelada." : "No se pudo acceder con Apple.",
                        details: nil))
  }

  private func finish(_ value: Any) {
    let callback = completion
    completion = nil
    controller = nil
    anchor = nil
    callback?(value)
  }
}

// La sesión de voz respeta las interrupciones del sistema y la salida de audio activa.
private final class NavigationVoiceCoordinator: NSObject, AVSpeechSynthesizerDelegate {
  private let synthesizer = AVSpeechSynthesizer()
  private var current: AVSpeechUtterance?
  private var interrupted = false

  override init() {
    super.init()
    synthesizer.delegate = self
    NotificationCenter.default.addObserver(
      self, selector: #selector(audioInterrupted(_:)),
      name: AVAudioSession.interruptionNotification, object: nil
    )
  }

  @objc private func audioInterrupted(_ notification: Notification) {
    guard let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
    interrupted = type == AVAudioSession.InterruptionType.began.rawValue
    if interrupted { stop() }
  }

  func speak(_ text: String) {
    guard !interrupted, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    current = nil
    synthesizer.stopSpeaking(at: .immediate)
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .allowBluetoothA2DP])
      try session.setActive(true)
    } catch {
      return
    }
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = AVSpeechSynthesisVoice(language: "es-CO")
      ?? AVSpeechSynthesisVoice(language: "es-ES")
    current = utterance
    synthesizer.speak(utterance)
  }

  func stop() {
    guard current != nil || synthesizer.isSpeaking else { return }
    current = nil
    synthesizer.stopSpeaking(at: .immediate)
    releaseSession()
  }

  private func releaseSession() {
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    if current === utterance {
      current = nil
      releaseSession()
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    if current === utterance {
      current = nil
      releaseSession()
    }
  }
}
