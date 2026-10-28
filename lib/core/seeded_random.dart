/// Deterministic pseudo-random generator (mulberry32).
///
/// The simulation must be reproducible: identical inputs, scenario version,
/// conditions and seed must yield identical outcomes on every platform, so we
/// do not rely on dart:math's Random, whose sequence is not specified.
class SeededRandom {
  SeededRandom(int seed) : _state = seed & 0xFFFFFFFF;

  int _state;

  /// Returns a double in [0, 1).
  double nextDouble() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = _state;
    t = _imul(t ^ (t >>> 15), t | 1);
    t ^= (t + _imul(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF;
    t &= 0xFFFFFFFF;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF) / 4294967296.0;
  }

  /// Returns a double uniformly distributed in [min, max).
  double range(double min, double max) => min + (max - min) * nextDouble();

  static int _imul(int a, int b) {
    final aLo = a & 0xFFFF, aHi = (a >>> 16) & 0xFFFF;
    final bLo = b & 0xFFFF, bHi = (b >>> 16) & 0xFFFF;
    return (aLo * bLo + (((aHi * bLo + aLo * bHi) & 0xFFFF) << 16)) &
        0xFFFFFFFF;
  }
}
