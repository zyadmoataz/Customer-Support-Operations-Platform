import { useState } from 'react'
import { Inbox, CheckCircle2, Clock, Star, Zap } from 'lucide-react'
import { MOCK_PREVIEW_TICKETS } from './PlatformPreviewData'
import { PlatformPreviewTabs } from './PlatformPreviewTabs'

export function PlatformPreview() {
  const [activeTab, setActiveTab] = useState<'queue' | 'resolution' | 'sla'>('queue')
  const [activeFilter, setActiveFilter] = useState<'all' | 'urgent' | 'resolved'>('all')

  const filteredTickets = MOCK_PREVIEW_TICKETS.filter((t) => {
    if (activeFilter === 'urgent') return t.priority === 'urgent'
    if (activeFilter === 'resolved') return t.status === 'resolved'
    return true
  })

  return (
    <section id="platform-preview" className="w-full max-w-6xl mx-auto my-12 px-4">
      <div className="rounded-3xl glass-panel p-6 sm:p-10 border border-brand-border shadow-glow relative overflow-hidden">
        {/* Ambient Top Glow */}
        <div className="absolute top-0 left-1/2 -translate-x-1/2 w-3/4 h-24 bg-gradient-to-b from-brand-primary/15 to-transparent blur-2xl pointer-events-none" />

        {/* Section Header */}
        <div className="flex flex-col md:flex-row md:items-end justify-between gap-6 pb-6 border-b border-brand-border relative z-10">
          <div>
            <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full text-[11px] font-bold uppercase tracking-wider bg-brand-primary/10 text-brand-primary border border-brand-primary mb-2">
              <Zap className="w-3.5 h-3.5 text-brand-primary" />
              <span>Interactive Command Center Preview</span>
            </div>
            <h2 className="text-2xl sm:text-3xl font-extrabold text-text-primary tracking-tight">
              Support Operations Dashboard
            </h2>
            <p className="text-xs sm:text-sm text-text-tertiary mt-1">
              Simulate real-world customer triage, agent workflows, and managerial SLA compliance.
            </p>
            <p className="inline-flex items-center gap-1.5 mt-2 text-[11px] font-semibold text-state-warning">
              <span className="w-1.5 h-1.5 rounded-full bg-state-warning" />
              Demo workspace: the tickets and accounts are seeded sample data.
            </p>
          </div>

          {/* Perspective Switcher */}
          <div className="flex items-center gap-1 sm:gap-1.5 p-1 rounded-2xl bg-brand-surface/90 border border-brand-border overflow-x-auto max-w-full flex-nowrap scrollbar-none self-stretch sm:self-start md:self-auto">
            <button
              onClick={() => setActiveTab('queue')}
              className={`flex-1 sm:flex-initial px-3 sm:px-3.5 py-1.5 rounded-xl text-xs font-semibold whitespace-nowrap transition-all ${
                activeTab === 'queue' ? 'bg-brand-primary text-text-primary shadow-md' : 'text-text-tertiary hover:text-text-primary'
              }`}
            >
              Triage Queue
            </button>
            <button
              onClick={() => setActiveTab('resolution')}
              className={`flex-1 sm:flex-initial px-3 sm:px-3.5 py-1.5 rounded-xl text-xs font-semibold whitespace-nowrap transition-all ${
                activeTab === 'resolution' ? 'bg-brand-primary text-text-primary shadow-md' : 'text-text-tertiary hover:text-text-primary'
              }`}
            >
              Resolution Desk
            </button>
            <button
              onClick={() => setActiveTab('sla')}
              className={`flex-1 sm:flex-initial px-3 sm:px-3.5 py-1.5 rounded-xl text-xs font-semibold whitespace-nowrap transition-all ${
                activeTab === 'sla' ? 'bg-brand-primary text-text-primary shadow-md' : 'text-text-tertiary hover:text-text-primary'
              }`}
            >
              SLA Analytics
            </button>
          </div>
        </div>

        {/* What the panel shows - capability labels, no invented figures */}
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-4 my-6">
          <div className="p-4 sm:p-5 rounded-2xl bg-brand-surface/80 border border-brand-border hover:-translate-y-1 hover:border-brand-hover transition-all">
            <div className="flex items-center justify-between text-xs text-text-tertiary mb-1">
              <span>Queue</span>
              <Inbox className="w-4 h-4 text-brand-primary" />
            </div>
            <div className="text-sm font-bold text-text-primary tracking-tight">One-click claim</div>
            <span className="text-[11px] text-text-tertiary">A second claim on the same ticket is rejected by the database.</span>
          </div>

          <div className="p-4 sm:p-5 rounded-2xl bg-brand-surface/80 border border-brand-border hover:-translate-y-1 hover:border-brand-hover transition-all">
            <div className="flex items-center justify-between text-xs text-text-tertiary mb-1">
              <span>Thread</span>
              <Clock className="w-4 h-4 text-state-info" />
            </div>
            <div className="text-sm font-bold text-text-primary tracking-tight">Public and internal</div>
            <span className="text-[11px] text-text-tertiary">Internal notes share the thread but never reach the customer query.</span>
          </div>

          <div className="p-4 sm:p-5 rounded-2xl bg-brand-surface/80 border border-brand-border hover:-translate-y-1 hover:border-brand-hover transition-all">
            <div className="flex items-center justify-between text-xs text-text-tertiary mb-1">
              <span>QA</span>
              <Star className="w-4 h-4 text-state-warning" />
            </div>
            <div className="text-sm font-bold text-text-primary tracking-tight">Manager rating</div>
            <span className="text-[11px] text-text-tertiary">Only a manager can grade a resolved ticket; agents cannot.</span>
          </div>

          <div className="p-4 sm:p-5 rounded-2xl bg-brand-surface/80 border border-brand-border hover:-translate-y-1 hover:border-brand-hover transition-all">
            <div className="flex items-center justify-between text-xs text-text-tertiary mb-1">
              <span>Staff</span>
              <CheckCircle2 className="w-4 h-4 text-state-success" />
            </div>
            <div className="text-sm font-bold text-text-primary tracking-tight">Deactivation</div>
            <span className="text-[11px] text-text-tertiary">Deactivating an agent returns their open tickets to the queue.</span>
          </div>
        </div>

        {/* Tab Content Components */}
        <PlatformPreviewTabs
          activeTab={activeTab}
          activeFilter={activeFilter}
          onFilterChange={setActiveFilter}
          filteredTickets={filteredTickets}
        />
      </div>
    </section>
  )
}
