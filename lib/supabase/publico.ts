import { createClient } from "@supabase/supabase-js";

// Cliente de Supabase para leer datos PÚBLICOS (horarios, competencias, videos).
// Usa la llave "publishable", así que solo puede ver lo que las reglas
// de seguridad (RLS) permiten a cualquier visitante.
export function supabasePublico() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const llave = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;

  if (!url || !llave) {
    throw new Error(
      "Faltan NEXT_PUBLIC_SUPABASE_URL o NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY en .env.local",
    );
  }

  return createClient(url, llave, { auth: { persistSession: false } });
}
