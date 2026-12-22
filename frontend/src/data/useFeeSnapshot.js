import { useEffect, useState } from "react";

// The request identity includes the selected session (or month) via load.
// Never render a previous scope while waiting for the new request.
export function useFeeSnapshot(schoolId, version, load) {
  const [result, setResult] = useState(null);
  useEffect(() => {
    if (!schoolId) {
      setResult(null);
      return;
    }
    let active = true;
    load().then(
      (value) => {
        if (active) setResult({ schoolId, version, load, value });
      },
      () => {
        if (active) setResult({ schoolId, version, load, failed: true });
      }
    );
    return () => {
      active = false;
    };
  }, [schoolId, version, load]);
  return schoolId && result?.schoolId === schoolId && result.version === version && result.load === load ? result : null;
}
