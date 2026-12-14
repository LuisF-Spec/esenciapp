import { Suspense } from "react";
import { connection } from "next/server";
import { supabasePublico } from "@/lib/supabase/publico";

export const metadata = { title: "Horarios · Esencia Jiu Jitsu & MMA" };

type Horario = {
  id: number;
  dia_semana: number;
  hora_inicio: string;
  hora_fin: string;
  disciplina: string;
  nivel: string;
  profesor: string | null;
  cupo: number | null;
};

const DIAS = ["", "Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"];

// "07:00:00" -> "07:00"
const hora = (h: string) => h.slice(0, 5);

export default function HorariosPage() {
  return (
    <main className="mx-auto w-full max-w-md flex-1 px-4 py-8">
      <h1 className="font-titulo text-3xl font-bold text-marino">Horarios</h1>
      <p className="mt-1 text-sm text-acero-oscuro">Clases de la semana</p>

      <Suspense fallback={<p className="mt-8 text-acero-oscuro">Cargando horarios…</p>}>
        <ListaHorarios />
      </Suspense>
    </main>
  );
}

async function ListaHorarios() {
  await connection(); // siempre leer datos frescos de la base de datos

  const { data, error } = await supabasePublico()
    .from("horarios")
    .select("id, dia_semana, hora_inicio, hora_fin, disciplina, nivel, profesor, cupo")
    .order("dia_semana")
    .order("hora_inicio");

  if (error) {
    return (
      <p className="mt-8 rounded-lg bg-red-50 p-4 text-red-700">
        No pudimos cargar los horarios: {error.message}
      </p>
    );
  }

  const horarios = (data ?? []) as Horario[];
  if (horarios.length === 0) {
    return <p className="mt-8 text-acero-oscuro">Todavía no hay horarios publicados.</p>;
  }

  // Agrupar las clases por día
  const porDia = new Map<number, Horario[]>();
  for (const h of horarios) {
    porDia.set(h.dia_semana, [...(porDia.get(h.dia_semana) ?? []), h]);
  }

  return (
    <div className="mt-6 space-y-6">
      {[...porDia.entries()].map(([dia, clases]) => (
        <section key={dia}>
          <h2 className="font-titulo text-lg font-semibold text-marino-oscuro">{DIAS[dia]}</h2>
          <ul className="mt-2 space-y-2">
            {clases.map((c) => (
              <li
                key={c.id}
                className="flex items-center justify-between rounded-xl bg-white p-4 shadow-sm ring-1 ring-acero/40"
              >
                <div>
                  <p className="font-semibold text-marino">{c.disciplina}</p>
                  <p className="text-sm text-acero-oscuro">
                    {c.nivel}
                    {c.profesor ? ` · ${c.profesor}` : ""}
                  </p>
                </div>
                <p className="font-titulo font-semibold text-marino-oscuro">
                  {hora(c.hora_inicio)}–{hora(c.hora_fin)}
                </p>
              </li>
            ))}
          </ul>
        </section>
      ))}
    </div>
  );
}
