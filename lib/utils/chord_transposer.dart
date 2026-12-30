// lib/utils/chord_transposer.dart
//
// Transpone TODOS los acordes de un texto de canción por una cantidad de
// semitonos, dejando intacta la letra y las palabras clave (CORO, VERSO,
// etc.). Usa el mismo regex/lógica que parseLyrics()/transposeChord() en
// Vcanciones.dart — si cambias el regex en un lado, cámbialo en el otro.
//
// Pensado para transposición "de una sola vez" (por ejemplo, al generar un
// PDF con una tonalidad distinta a la guardada), a diferencia del
// transposeValue en vivo de Vcanciones.dart que solo cambia lo que se ve
// en pantalla sin tocar el texto.
//
// IMPORTANTE: la elección entre sostenidos y bemoles ya NO depende del
// signo de los semitonos (eso daba resultados incorrectos, ej. "Gbm" en
// vez de "F#m" cuando la tonalidad es A). Ahora se basa en la tonalidad de
// DESTINO: cada tonalidad mayor/menor tiene una preferencia estándar de
// notación según el círculo de quintas (A -> sostenidos, Eb -> bemoles,
// F#m -> sostenidos porque su relativa mayor es A, etc.), y esa preferencia
// se aplica a TODOS los acordes de la canción por igual.

final String _suffix =
    r'(?:maj7|maj|min|dim7|dim|aug|sus\d*|add\d*|m7|m9|m6|m|[°+])?';
final String _bassPart = r'(?:\/[A-G][#b]?' + _suffix + r'\d*)*';
final String _chordUnit = r'[A-G][#b]?' + _suffix + r'\d*' + _bassPart;

final RegExp _chordRegex = RegExp(
  r'(?:(?<=^)|(?<=\s))' +
      '(?:$_chordUnit)' +
      '(?:-(?:$_chordUnit))*' +
      r'(?:(?=$)|(?=[\s/]))',
);

const List<String> _sharpScale = [
  'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'
];
const List<String> _flatScale = [
  'C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'
];

/// Preferencia estándar de notación (sostenidos vs. bemoles) por clase de
/// altura (0=C .. 11=B), para tonalidades MAYORES, según el círculo de
/// quintas. true = sostenidos, false = bemoles.
///
///   0  C   -> sostenidos (sin alteraciones, da igual; por convención true)
///   1  Db  -> bemoles  (Db mayor, 5 bemoles; vs C# mayor, 7 sostenidos: raro)
///   2  D   -> sostenidos (2 sostenidos)
///   3  Eb  -> bemoles  (3 bemoles)
///   4  E   -> sostenidos (4 sostenidos)
///   5  F   -> bemoles  (1 bemol)
///   6  F#  -> sostenidos (6 sostenidos; más común que Gb/6 bemoles)
///   7  G   -> sostenidos (1 sostenido)
///   8  Ab  -> bemoles  (4 bemoles)
///   9  A   -> sostenidos (3 sostenidos)
///   10 Bb  -> bemoles  (2 bemoles)
///   11 B   -> sostenidos (5 sostenidos)
const List<bool> _useSharpsForMajorPitchClass = [
  true, false, true, false, true, false,
  true, true, false, true, false, true,
];

int _pitchClassOf(String root) {
  int index = _sharpScale.indexOf(root);
  if (index != -1) return index;
  return _flatScale.indexOf(root);
}

/// Determina si, dada una tonalidad (mayor o menor, ej. "A", "Eb", "F#m"),
/// conviene escribir los acordes de esa canción con sostenidos o bemoles.
/// Para tonalidades menores se usa la preferencia de su relativa mayor
/// (raíz + 3 semitonos). Si no se puede determinar, por defecto usa
/// sostenidos.
bool useSharpsForKey(String tonalidad) {
  final t = tonalidad.trim();
  if (t.isEmpty) return true;

  final m = RegExp(r'^([A-G][#b]?)(.*)$').firstMatch(t);
  if (m == null) return true;
  final root = m.group(1)!;
  final rest = m.group(2)!;
  final isMinor = rest == 'm'; // tonalidad tipo "F#m"; "maj"/"dim"/etc. no aplica aquí

  int pc = _pitchClassOf(root);
  if (pc == -1) return true;

  if (isMinor) {
    pc = (pc + 3) % 12; // relativa mayor
  }
  return _useSharpsForMajorPitchClass[pc];
}

/// Transpone un solo acorde (ej. "C#m7") por [semitones].
///
/// [useSharps] fija explícitamente la notación a usar (true=sostenidos,
/// false=bemoles), normalmente obtenida con [useSharpsForKey] a partir de
/// la tonalidad de destino de la canción. Si se omite, cae al criterio
/// antiguo basado en el signo de [semitones] (se mantiene solo por
/// compatibilidad con otros usos puntuales de esta función).
String transposeChordToken(String chord, int semitones, {bool? useSharps}) {
  if (semitones == 0 && useSharps == null) return chord;

  if (chord.contains('-')) {
    return chord
        .split('-')
        .map((c) => transposeChordToken(c, semitones, useSharps: useSharps))
        .join('-');
  }
  if (chord.contains('/')) {
    return chord
        .split('/')
        .map((c) => transposeChordToken(c, semitones, useSharps: useSharps))
        .join('/');
  }

  final m = RegExp(r'^([A-G][#b]?)(.*)$').firstMatch(chord);
  if (m == null) return chord;
  final root = m.group(1)!;
  final suffix = m.group(2)!;

  int index = _sharpScale.indexOf(root);
  bool hadSharp = true;
  if (index == -1) {
    index = _flatScale.indexOf(root);
    hadSharp = false;
  }
  if (index == -1) return chord;

  int newIndex = (index + semitones) % 12;
  if (newIndex < 0) newIndex += 12;

  final bool resolvedUseSharps = useSharps ??
      (semitones > 0
          ? true
          : semitones < 0
              ? false
              : hadSharp);

  final List<String> outScale = resolvedUseSharps ? _sharpScale : _flatScale;

  return '${outScale[newIndex]}$suffix';
}

/// Transpone TODOS los acordes dentro de un texto completo de canción
/// (letra + acordes + keywords), por [semitones]. La letra y las palabras
/// clave (CORO, VERSO, etc.) quedan intactas — solo se tocan los tokens
/// que matchean como acordes.
///
/// [tonalidadDestino] (opcional) es la tonalidad a la que llega la canción
/// DESPUÉS de transponer (ej. si estaba en "G" y subes 2 semitonos, pásale
/// "A"). Se usa para decidir sostenidos/bemoles de forma consistente en
/// toda la canción según el círculo de quintas. Si no se provee, se usa
/// el criterio antiguo basado en el signo de los semitonos.
String transposeSongText(String text, int semitones, {String? tonalidadDestino}) {
  if (semitones == 0) return text;

  final bool? useSharps =
      tonalidadDestino != null ? useSharpsForKey(tonalidadDestino) : null;

  final buffer = StringBuffer();

  for (final line in text.split('\n')) {
    int currentIndex = 0;
    for (final match in _chordRegex.allMatches(line)) {
      buffer.write(line.substring(currentIndex, match.start));
      buffer.write(
        transposeChordToken(match.group(0)!, semitones, useSharps: useSharps),
      );
      currentIndex = match.end;
    }
    buffer.write(line.substring(currentIndex));
    buffer.write('\n');
  }

  // El split/join agrega un '\n' extra al final; lo recortamos para no
  // acumular saltos de línea de más respecto al texto original.
  final result = buffer.toString();
  return result.endsWith('\n') ? result.substring(0, result.length - 1) : result;
}

/// Transpone el nombre de la tonalidad general (ej. "E" -> "F#" con +2),
/// para que el PDF muestre la tonalidad correcta en la cabecera. La
/// tonalidad resultante decide su propia notación (sostenidos/bemoles)
/// según el círculo de quintas, aplicada sobre su propia clase de altura.
String transposeKeyName(String tonalidad, int semitones) {
  if (semitones == 0 || tonalidad.trim().isEmpty) return tonalidad;

  // 1er paso: transponer con un criterio provisional solo para obtener la
  // clase de altura correcta (la ortografía exacta aquí no importa todavía).
  final provisional = transposeChordToken(tonalidad.trim(), semitones);

  // 2do paso: ahora que sabemos a qué nota/tonalidad llegamos, resolvemos
  // la notación final según el círculo de quintas.
  final bool finalUseSharps = useSharpsForKey(provisional);
  return transposeChordToken(tonalidad.trim(), semitones, useSharps: finalUseSharps);
}