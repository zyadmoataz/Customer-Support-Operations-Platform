import { ArrowRight, KeyRound, MessageSquare, Star } from 'lucide-react'

// The demo has no customers of its own, so this section walks a visitor through
// the three flows the seeded accounts can actually run. No invented quotes.
export function TestimonialsSection() {
  const flows = [
    {
      step: 'Step 1',
      title: 'Raise a ticket as a customer',
      body: 'Sign in as customer@portal.com, open a ticket with a category and priority, attach a file, then follow its status and SLA on the dashboard.',
      icon: <MessageSquare className="w-4 h-4" />,
      account: 'customer@portal.com'
    },
    {
      step: 'Step 2',
      title: 'Work it as a support agent',
      body: 'Sign in to the staff workspace as agent@support.com, claim the ticket from the queue, then post a public reply and an internal note on the same thread.',
      icon: <KeyRound className="w-4 h-4" />,
      account: 'agent@support.com'
    },
    {
      step: 'Step 3',
      title: 'Audit it as the manager',
      body: 'Sign in as manager@support.com, resolve the ticket with a closing summary, record a QA rating, and watch the agent scorecard update.',
      icon: <Star className="w-4 h-4" />,
      account: 'manager@support.com'
    }
  ]

  return (
    <section className="w-full max-w-6xl mx-auto my-16 px-4">
      <div className="text-center max-w-2xl mx-auto mb-12">
        <h2 className="text-2xl sm:text-3xl font-extrabold text-text-primary tracking-tight">
          Run the whole ticket lifecycle yourself
        </h2>
        <p className="text-xs sm:text-sm text-text-tertiary mt-2">
          Three seeded accounts, one ticket, three roles. Each step is a real flow against the demo database,
          and every account uses the password <span className="font-mono text-text-secondary">password123</span>.
        </p>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-3 gap-6">
        {flows.map((flow) => (
          <div
            key={flow.step}
            className="rounded-3xl bg-brand-surface p-6 sm:p-8 border border-brand-border transition-all duration-300 hover:-translate-y-1 hover:border-brand-hover flex flex-col justify-between group"
          >
            <div>
              <div className="flex items-center justify-between mb-4">
                <span className="text-[11px] font-bold uppercase tracking-wider text-brand-primary">{flow.step}</span>
                <span className="p-2 rounded-xl bg-brand-elevated/80 text-text-secondary">{flow.icon}</span>
              </div>
              <h3 className="text-sm font-bold text-text-primary mb-2">{flow.title}</h3>
              <p className="text-xs sm:text-sm text-text-secondary leading-relaxed">{flow.body}</p>
            </div>

            <div className="mt-6 pt-4 border-t border-brand-border flex items-center justify-between gap-3">
              <span className="font-mono text-[11px] text-text-tertiary">{flow.account}</span>
              <ArrowRight className="w-4 h-4 text-text-muted group-hover:text-brand-primary transition-colors" />
            </div>
          </div>
        ))}
      </div>
    </section>
  )
}
