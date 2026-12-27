// Terms, privacy and licences for the consumer iPhone app (lib/product.js LOCAL_ONLY). Written
// from what this build does, so it can only claim what the code does. It names no company, no
// contact and no effective date: those are the owner's to supply and approve before release
// (docs/release/BARBELL_RELEASE_CHECKLIST.md). Until then it says it is a draft.
import { Button } from '../components/ui.jsx'

const DRAFT = 'Draft. Not yet approved for release.'

const PRIVACY = [
  ['What Barbell stores', 'Your name if you give one, your goals and training preferences, your plan, your workouts, your body weight and any gym cards you add. All of it is stored on this iPhone, inside the app.'],
  ['What leaves your iPhone', 'Nothing, unless you send it yourself. Barbell has no account, no server, no ads and no analytics, and it works without an internet connection. When you export a backup or print a plan, you choose where that file goes.'],
  ['iPhone backups', 'If you back up your iPhone with iCloud or a computer, that backup can include Barbell’s data, like other apps. Apple’s terms apply to it.'],
  ['Camera', 'Used only while you scan a gym card. The picture is read on the phone and is not saved.'],
  ['Notifications', 'Rest timer and workout reminders are created on the phone. Barbell asks before sending any.'],
  ['Deleting your data', 'Profile → Reset everything erases the data Barbell keeps on this iPhone, including its recovery copies. Files you exported stay where you put them. Deleting the app also deletes its data.']
]
const TERMS = [
  ['What Barbell is', 'A tool for planning and logging your own training. Plans come from fixed rules applied to your answers.'],
  ['Not medical advice', 'Barbell does not know your health. Ask a doctor or a qualified trainer before starting if you are injured, pregnant, unwell or unsure. Stop if something hurts.'],
  ['Your choices', 'You decide which exercises to do and how much to lift. No result is promised.'],
  ['Your data', 'It is yours and it lives on this iPhone. If you lose the phone without a backup, it cannot be recovered. Export a backup from time to time.'],
  ['Open source', 'Barbell is free software under the GNU AGPL v3, provided as is and without warranty.']
]
const LICENSES = [
  ['Barbell', 'Based on openGym by Duarte Santos. GNU Affero General Public License v3 or later, with an app store exception.'],
  ['Exercise names and instructions', 'hasaneyldrm/exercises-dataset, MIT License. The text originates from ExerciseDB.'],
  ['Body diagram', 'MuscleMap by Melih Colpan, MIT License.'],
  ['QR codes', 'lean-qr by David Evans, MIT License. jsQR by Cosmo Wolfe, Apache License 2.0.'],
  ['App framework', 'React, React Router and Zustand, MIT License. Capacitor by Ionic, MIT License.'],
  ['Typeface', 'Poppins, SIL Open Font License 1.1.']
]

function Page({ title, items, note, close }) {
  return <div className="legal-reader">
    <h1>{title}</h1>
    {note && <p className="legal-note">{note}</p>}
    {items.map(([h, p]) => <section key={h}><h2>{h}</h2><p>{p}</p></section>)}
    <Button variant="primary" onClick={close}>Done</Button>
  </div>
}
export const LocalPrivacy = ({ close }) => <Page title="Privacy" items={PRIVACY} note={DRAFT} close={close} />
export const LocalTerms = ({ close }) => <Page title="Terms" items={TERMS} note={DRAFT} close={close} />
export const LocalLicenses = ({ close }) => <Page title="Licences" items={LICENSES} close={close} />
