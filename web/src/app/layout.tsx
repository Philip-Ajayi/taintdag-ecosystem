import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "TaintDAG — Deterministic Engineering Dependency & Escrow Studio",
  description:
    "O(1) specification revision tracking, bounded DAG constraint verification, and milestone ugnot escrows on Gno.land.",
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en" className="dark">
      <body className="min-h-screen antialiased selection:bg-amber-500/30 selection:text-amber-200">
        {children}
      </body>
    </html>
  );
}
