import Foundation

/// How long one turn may run, approval waits included. Coding turns build and test, so the
/// default is an hour; the maximum only guards against a turn nobody will ever stop.
public enum TurnLimit {
  public static let standard = 3600
  public static let maximum = 14_400
}
