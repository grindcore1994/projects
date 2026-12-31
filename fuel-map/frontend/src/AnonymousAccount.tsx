import { useEffect, useState } from 'react'
import type { FormEvent } from 'react'
import { Copy, KeyRound, RotateCw } from 'lucide-react'
import { toast } from 'sonner'
import { Button } from '@/components/ui/button'
import { Card, CardContent, CardHeader, CardTitle } from '@/components/ui/card'
import { Input } from '@/components/ui/input'

type RecoveryState = { available: boolean; has_key: boolean }

export function AnonymousAccount({ name }: { name?: string }) {
  const [state, setState] = useState<RecoveryState | null>(null)
  const [code, setCode] = useState('')
  const [restore, setRestore] = useState('')
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    fetch('/api/account/recovery').then(response => response.json()).then(setState).catch(() => setState({ available: false, has_key: false }))
  }, [])

  async function create() {
    setBusy(true)
    try {
      const response = await fetch('/api/account/recovery/create', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' })
      if (!response.ok) throw new Error()
      const data = await response.json()
      setCode(data.code)
      setState({ available: true, has_key: true })
      toast.success('Новый ключ создан. Сохраните его сейчас.')
    } catch { toast.error('Не удалось создать ключ') } finally { setBusy(false) }
  }

  async function restoreAccount(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!restore.trim()) return
    setBusy(true)
    try {
      const response = await fetch('/api/account/recovery/restore', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ code: restore.trim() }) })
      if (!response.ok) throw new Error()
      location.reload()
    } catch { toast.error('Ключ не подошёл. Проверьте его и попробуйте снова.') } finally { setBusy(false) }
  }

  return <Card className="recovery-card"><CardHeader><CardTitle><KeyRound size={18}/> Анонимный профиль</CardTitle></CardHeader><CardContent>
    <p><strong>{name || 'Ваш профиль'}</strong></p>
    <p className="muted">Вы уже вошли на этом устройстве. Для доступа с другого устройства сохраните ключ восстановления. Телефон, email и внешние аккаунты не нужны.</p>
    {state?.available === false ? <p className="muted">Ключи включим после подключения постоянного хранилища. Пока доступ сохраняется только в этом браузере.</p> : <>
      <Button variant="outline" disabled={busy || !state} onClick={create}><RotateCw size={15}/>{state?.has_key ? 'Заменить ключ' : 'Создать ключ'}</Button>
      {code && <div className="recovery-secret"><small>Показываем только сейчас. Сохраните в надёжном месте.</small><code>{code}</code><Button variant="secondary" onClick={() => navigator.clipboard.writeText(code).then(() => toast.success('Ключ скопирован')).catch(() => toast.error('Скопируйте ключ вручную'))}><Copy size={15}/> Скопировать</Button></div>}
      {state?.has_key && !code && <p className="muted">Ключ уже создан. Его нельзя посмотреть снова; новый ключ отменит прежний.</p>}
      <form onSubmit={restoreAccount}><Input aria-label="Ключ восстановления" value={restore} onChange={event => setRestore(event.target.value)} placeholder="PB-XXXX-XXXX-…" autoComplete="off" spellCheck={false}/><Button disabled={busy || !restore.trim()}>Восстановить на этом устройстве</Button></form>
    </>}
    <p className="muted">Любой, у кого есть ключ, может открыть ваш профиль. Если потерять и ключ, и доступ на всех устройствах, восстановить профиль будет нельзя.</p>
  </CardContent></Card>
}
