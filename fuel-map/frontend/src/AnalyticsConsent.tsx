import { useEffect, useState } from 'react'
import { Button } from '@/components/ui/button'

const choiceKey = 'pb_analytics_consent'

function settings() {
  const script = document.querySelector<HTMLMetaElement>('meta[name="pb-analytics-script"]')?.content
  const domain = document.querySelector<HTMLMetaElement>('meta[name="pb-analytics-domain"]')?.content
  return script && domain ? { script, domain } : null
}

function startAnalytics() {
  const config = settings()
  if (!config || document.querySelector('[data-pb-analytics]')) return
  const script = document.createElement('script')
  script.src = config.script
  script.async = true
  script.dataset.domain = config.domain
  script.dataset.pbAnalytics = 'true'
  document.head.append(script)
}

export function AnalyticsConsent() {
  const enabled = Boolean(settings())
  const [choice, setChoice] = useState(() => localStorage.getItem(choiceKey))
  useEffect(() => { if (enabled && choice === 'accepted') startAnalytics() }, [choice, enabled])
  if (!enabled || choice) return null
  const decide = (value: 'accepted' | 'rejected') => { localStorage.setItem(choiceKey, value); setChoice(value) }
  return <aside className="consent-banner" aria-label="Настройки аналитики">
    <div><strong>Помогите улучшить карту</strong><p>С вашего согласия мы можем собирать необязательную статистику посещений. Карта работает и без неё.</p></div>
    <div className="consent-actions"><Button variant="outline" onClick={() => decide('rejected')}>Только необходимое</Button><Button onClick={() => decide('accepted')}>Разрешить аналитику</Button></div>
  </aside>
}
