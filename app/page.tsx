import Link from "next/link";

export default function Inicio() {
  return (
    <main className="mx-auto flex w-full max-w-md flex-1 flex-col justify-center px-4 py-12">
      <h1 className="font-titulo text-4xl font-bold text-marino">EsenciApp</h1>
      <p className="mt-2 text-acero-oscuro">Esencia Jiu Jitsu &amp; MMA</p>
      <Link
        href="/horarios"
        className="mt-8 rounded-xl bg-marino px-6 py-4 text-center font-semibold text-white hover:bg-marino-oscuro"
      >
        Ver horarios
      </Link>
    </main>
  );
}
