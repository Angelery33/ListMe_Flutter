/// Codifica [value] para usarlo como un único segmento de una ruta de la API.
///
/// Lanza [ArgumentError] si el valor está vacío o es `.` o `..`, ya que no se
/// codifican y la normalización de la URL cambiaría la ruta de destino.
String encodePathSegment(String value) {
  if (value.isEmpty || value == '.' || value == '..') {
    throw ArgumentError.value(value, 'value', 'Segmento de ruta no válido');
  }
  return Uri.encodeComponent(value);
}
