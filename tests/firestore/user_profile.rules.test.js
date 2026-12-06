
const { test, before, beforeEach, after } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');

const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');

const {
  doc,
  setDoc,
  updateDoc,
  serverTimestamp,
  deleteField,
} = require('firebase/firestore');

let testEnv;

// Emulator-Testumgebung einmal initialisieren.
before(async () => {
  const rules = fs.readFileSync(
    path.resolve(__dirname, '../../firestore.rules'),
    'utf8',
  );

  testEnv = await initializeTestEnvironment({
    projectId: 'demo-campusconnect',
    firestore: {
      host: '127.0.0.1',
      port: 8080,
      rules,
    },
  });
});

// Vor jedem Test einen definierten Ausgangszustand herstellen.
beforeEach(async () => {
  await testEnv.clearFirestore();

  // Testdaten ohne Security-Rules-Beschränkungen anlegen.
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      doc(context.firestore(), 'users', 'student-a'),
      {
        displayName: 'Student A',
        email: 'student-a@example.test',
        createdAt: new Date('2026-01-01T12:00:00Z'),
      },
    );
  });
});

// Ressourcen nach Abschluss aller Tests freigeben.
after(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

// CC-SEC-001
test('CC-SEC-001: Eigentümer darf eigenes Profil bearbeiten', async () => {
  const db = testEnv.authenticatedContext('student-a').firestore();

  await assertSucceeds(
    updateDoc(doc(db, 'users', 'student-a'), {
      displayName: 'Neuer Anzeigename',
    }),
  );
});

// CC-SEC-002
test('CC-SEC-002: Fremdes Profil darf nicht bearbeitet werden', async () => {
  const db = testEnv.authenticatedContext('student-b').firestore();

  await assertFails(
    updateDoc(doc(db, 'users', 'student-a'), {
      displayName: 'Manipulierter Anzeigename',
    }),
  );
});

// CC-SEC-003
test('CC-SEC-003: Benutzer darf keine Admin-Felder hinzufügen', async () => {
  const db = testEnv.authenticatedContext('student-a').firestore();

  await assertFails(
    updateDoc(doc(db, 'users', 'student-a'), {
      isAdmin: true,
    }),
  );
});

// CC-SEC-004
test('CC-SEC-004: Registrierung darf kein Admin-Feld enthalten', async () => {
  const db = testEnv.authenticatedContext('student-new').firestore();

  await assertFails(
    setDoc(doc(db, 'users', 'student-new'), {
      email: 'student-new@example.test',
      firstName: 'Max',
      lastName: 'Mustermann',
      displayName: 'Max Mustermann',
      createdAt: serverTimestamp(),
      isAdmin: true,
    }),
  );
});

// CC-SEC-005
test('CC-SEC-005: Gültige Registrierung ist erlaubt', async () => {
  const db = testEnv.authenticatedContext('student-valid').firestore();

  await assertSucceeds(
    setDoc(doc(db, 'users', 'student-valid'), {
      email: 'student-valid@example.test',
      firstName: 'Max',
      lastName: 'Mustermann',
      displayName: 'Max Mustermann',
      createdAt: serverTimestamp(),
    }),
  );
});

// CC-SEC-006
test('CC-SEC-006: Profilfelder dürfen aktualisiert werden', async () => {
  const db = testEnv.authenticatedContext('student-a').firestore();

  await assertSucceeds(
    updateDoc(doc(db, 'users', 'student-a'), {
      bio: 'Ich studiere Informatik.',
      location: 'Rostock',
      cohort: 'Informatik',
      updatedAt: serverTimestamp(),
    }),
  );
});

// CC-SEC-007
test('CC-SEC-007: Profilbild ändern und entfernen', async () => {
  const db = testEnv.authenticatedContext('student-a').firestore();
  const userRef = doc(db, 'users', 'student-a');

  await assertSucceeds(
    updateDoc(userRef, {
      photoUrl: 'https://example.test/profile.jpg',
      updatedAt: serverTimestamp(),
    }),
  );

  await assertSucceeds(
    updateDoc(userRef, {
      photoUrl: deleteField(),
      updatedAt: serverTimestamp(),
    }),
  );
});

// CC-SEC-008
test('CC-SEC-008: E-Mail-Adresse darf nicht manipuliert werden', async () => {
  const db = testEnv.authenticatedContext('student-a').firestore();

  await assertFails(
    updateDoc(doc(db, 'users', 'student-a'), {
      email: 'manipuliert@example.test',
      updatedAt: serverTimestamp(),
    }),
  );
});

// CC-SEC-009
test('CC-SEC-009: Registrierungszeitpunkt darf nicht verändert werden', async () => {
  const db = testEnv.authenticatedContext('student-a').firestore();

  await assertFails(
    updateDoc(doc(db, 'users', 'student-a'), {
      createdAt: new Date('2026-06-01T12:00:00Z'),
    }),
  );
});

test('CC-SEC-010: Vollständige Profilaktualisierung ist erlaubt', async () => {
  const db = testEnv.authenticatedContext('student-a').firestore();

  await assertSucceeds(
    updateDoc(doc(db, 'users', 'student-a'), {
      displayName: 'Max Mustermann',
      bio: 'Ich studiere Informatik.',
      location: 'Rostock',
      cohort: 'Informatik',
      searchTerms: [
        'max',
        'mustermann',
        'informatik',
        'rostock',
      ],
      updatedAt: serverTimestamp(),
    }),
  );
});

