import { useEffect, useState } from 'react'
import type { FormEvent } from 'react'
import { ArrowLeft, Send } from 'lucide-react'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card'
import { Input } from '@/components/ui/input'

export function Advertise({ onMap }: { onMap: () => void }) {
  const [available, setAvailable] = useState(false)
  const [name, setName] = useState('')
  const [platform, setPlatform] = useState<'telegram' | 'max'>('telegram')
  const [contact, setContact] = useState('')
  const [topic, setTopic] = useState('')
  const [consent, setConsent] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const [reference, setReference] = useState('')

  useEffect(() => {
    fetch('/api/advertise/state', { signal: AbortSignal.timeout(10000) })
      .then(response => response.ok ? response.json() : Promise.reject())
      .then(data => setAvailable(data.available === true))
      .catch(() => setAvailable(false))
  }, [])

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (busy || !available) return
    setBusy(true)
    setError('')
    try {
      const response = await fetch('/api/advertise/inquiries', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name: name.trim(), platform, contact: contact.trim(), topic: topic.trim(), consent }),
        signal: AbortSignal.timeout(15000),
      })
      if (!response.ok) {
        const data = await response.json().catch(() => ({}))
        throw new Error(data.error === 'rate_limited' ? 'Повторную заявку можно отправить через минуту.' : 'Заявка не отправлена. Проверьте поля и повторите попытку.')
      }
      const data = await response.json()
      if (!data.received || !data.reference) throw new Error('Не удалось подтвердить получение заявки.')
      setReference(data.reference)
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : 'Не удалось отправить заявку. Попробуйте ещё раз.')
    } finally {
      setBusy(false)
    }
  }

  return <div className="advertise-page">
    <div className="advertise-intro"><Badge variant="secondary">РЕКЛАМА НА КАРТЕ</Badge><h1>Покажите предложение водителям рядом.</h1><p>Размещение в списке АЗС и карточках заправок. Расскажите, что хотите рекламировать, и как с вами связаться.</p><Button variant="outline" onClick={onMap}><ArrowLeft/> Вернуться к карте</Button></div>
    <Card className="advertise-card"><CardHeader><CardTitle>{reference ? 'Заявка получена' : 'Заявка на размещение'}</CardTitle></CardHeader><CardContent>{reference ? <div className="advertise-success" role="status"><p>Мы сохранили заявку. Номер: <strong>{reference}</strong>. Ответим по указанному контакту после проверки.</p><Button onClick={onMap}>Открыть карту</Button></div> : <form onSubmit={submit}>
      <label>Как к вам обращаться<Input value={name} onChange={event => setName(event.target.value)} required minLength={2} maxLength={80} autoComplete="name" placeholder="Имя или название команды"/></label>
      <fieldset><legend>Где удобнее ответить</legend><label><input type="radio" name="platform" value="telegram" checked={platform === 'telegram'} onChange={() => setPlatform('telegram')}/> Telegram</label><label><input type="radio" name="platform" value="max" checked={platform === 'max'} onChange={() => setPlatform('max')}/> Max</label></fieldset>
      <label>Контакт в {platform === 'telegram' ? 'Telegram' : 'Max'}<Input value={contact} onChange={event => setContact(event.target.value)} required minLength={3} maxLength={120} placeholder={platform === 'telegram' ? '@username или ссылка на профиль' : 'Ссылка, ник или номер для связи'}/></label>
      <label>Тематика рекламы<textarea value={topic} onChange={event => setTopic(event.target.value)} required minLength={5} maxLength={500} rows={4} placeholder="Что вы предлагаете водителям и где хотите показывать рекламу?"/></label>
      <label className="advertise-consent"><input type="checkbox" checked={consent} onChange={event => setConsent(event.target.checked)} required/> Согласен на обработку указанных данных для ответа по заявке. <a href="/privacy">Политика конфиденциальности</a></label>
      {!available && <p className="advertise-note" role="status">Приём заявок откроется после подключения постоянного хранилища. Пока можно посмотреть форму, но контакт не будет отправлен.</p>}
      {error && <p className="advertise-error" role="alert">{error}</p>}
      <Button className="full" type="submit" disabled={!available || !consent || busy}>{busy ? 'Отправляем…' : 'Отправить заявку'} <Send/></Button>
    </form>}</CardContent></Card>
  </div>
}
