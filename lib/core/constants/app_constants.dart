/// Constantes de la app: claves de entorno, tablas y medidas.
class EnvKeys {
  EnvKeys._();

  static const supabaseUrl = 'SUPABASE_URL';
  static const supabaseKey = 'SUPABASE_PUBLISHABLE_KEY';
}

class Tablas {
  Tablas._();

  static const empresas = 'empresas';
  static const perfiles = 'perfiles';
  static const productos = 'productos';
  static const clientes = 'clientes';
  static const seriesComprobante = 'series_comprobante';
}

class AppRadios {
  AppRadios._();

  static const double control = 8;
  static const double tarjeta = 12;
}

class AppTextos {
  AppTextos._();

  static const nombreApp = 'VendeYa';
}
