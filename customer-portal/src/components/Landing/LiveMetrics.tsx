import { Database, Layers, ShieldCheck, UserCheck } from 'lucide-react'

// Facts about how this demo is built, each one visible in the repository.
// No performance percentages: the project has no production traffic to measure.
export function LiveMetrics() {
  const facts = [
    {
      stat: "2",
      label: "Frontends, one schema",
      desc: "A React 19 customer portal and an Angular 18 staff workspace reading and writing the same PostgreSQL tables.",
      icon: <Layers className="w-5 h-5 text-brand-primary" />
    },
    {
      stat: "4",
      label: "Tables under RLS",
      desc: "profiles, support_requests, ticket_messages and ticket_attachments all have row-level security enabled.",
      icon: <Database className="w-5 h-5 text-state-info" />
    },
    {
      stat: "7",
      label: "Role-checked RPCs",
      desc: "Signup, reopen, staff lifecycle and the agent scorecard are SECURITY DEFINER functions that check the caller's role.",
      icon: <UserCheck className="w-5 h-5 text-state-success" />
    },
    {
      stat: "32",
      label: "Access-model assertions",
      desc: "A test suite applies the migrations to a real PostgreSQL and asserts what each role can and cannot see.",
      icon: <ShieldCheck className="w-5 h-5 text-state-warning" />
    }
  ]

  return (
    <section id="metrics" className="w-full max-w-6xl mx-auto my-16 px-4">
      <div className="rounded-3xl glass-panel p-8 sm:p-12 border border-brand-primary bg-gradient-to-r from-brand-primary/10 via-brand-surface/50 to-state-success/10 shadow-glow">
        <div className="text-center max-w-2xl mx-auto mb-10">
          <h2 className="text-2xl sm:text-3xl font-extrabold text-text-primary tracking-tight">
            What is actually enforced here
          </h2>
          <p className="text-xs sm:text-sm text-text-tertiary mt-2">
            Every figure below describes code in this repository, not production traffic. The demo data is seeded
            and the accounts are shared, so treat anything you see inside the app as sample data.
          </p>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-6">
          {facts.map((m, idx) => (
            <div key={idx} className="p-5 sm:p-6 rounded-2xl bg-brand-surface/80 border border-brand-border transition-all duration-300 hover:-translate-y-1 hover:border-brand-hover flex flex-col justify-between">
              <div>
                <div className="p-2.5 rounded-xl bg-brand-elevated/80 w-fit mb-4">
                  {m.icon}
                </div>
                <div className="text-3xl sm:text-4xl font-extrabold text-text-primary tracking-tight mb-1">
                  {m.stat}
                </div>
                <h4 className="text-xs font-bold uppercase tracking-wider text-text-secondary mb-2">{m.label}</h4>
              </div>
              <p className="text-xs text-text-tertiary leading-relaxed border-t border-brand-border pt-3">
                {m.desc}
              </p>
            </div>
          ))}
        </div>
      </div>
    </section>
  )
}
