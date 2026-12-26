/**
 * 위시 문서가 가리키는 사진 파일 이름 전부: 대표(GH-36), 나머지(GH-206, 순서대로 줄바꿈으로 이은 문자열), 이룬 날 사진(GH-153)
 */
function photoNames(wish) {
  const more = typeof wish?.morePhotoFileNames === 'string' ? wish.morePhotoFileNames.split('\n') : [];
  return [wish?.photoFileName, ...more, wish?.finishPhotoFileName].filter(Boolean);
}

/**
 * 위시 문서가 바뀔 때 더는 쓰지 않는 사진 파일 이름들을 고른다 (GH-93 R-42, 설계 §7, GH-153, GH-206).
 * - 삭제 표시가 새로 붙으면 그 위시의 사진을 모두 지운다. 삭제가 이기므로 updatedAt과 상관없다.
 * - 문서 어디에도 남지 않은 이름(바꾸기·지우기)을 지운다. 필드별로 보지 않는다 — 순서를 바꾸면 이름이
 *   대표 필드와 목록 필드 사이를 옮겨 다니는데, 그 파일은 계속 쓰고 있다.
 *   단, 늦게 올라온 옛 값(updatedAt이 더 작음)이면 지우지 않는다. 더 새 값을 가진 기기가 곧 다시 올려 되돌리는데,
 *   그때 그 사진 파일이 서버에 남아 있어야 한다.
 * 사진 이름은 `{위시id}-{uuid}.jpg`라 다른 위시와 겹치지 않는다. 지울 것이 없으면 빈 배열이다.
 */
export function photoToDelete(before, after) {
  const wasDeleted = before?.deletedAt != null;
  const isDeleted = after?.deletedAt != null;
  const names = photoNames(before);
  if (isDeleted && !wasDeleted) return names;
  if ((after?.updatedAt ?? 0) < (before?.updatedAt ?? 0)) return [];
  const kept = new Set(photoNames(after));
  return names.filter((name) => !kept.has(name));
}

/** 고른 사진을 Storage에서 지운다. 이미 없으면 그대로 둔다(재시도 안전). 지운 파일 경로들을 돌려준다 */
export async function cleanupWishPhoto({ bucket, before, after }) {
  const ownerUid = before?.ownerUid;
  if (!ownerUid) return [];
  const paths = photoToDelete(before, after).map((name) => `wishPhotos/${ownerUid}/${name}`);
  await Promise.all(paths.map((path) => bucket.file(path).delete({ ignoreNotFound: true })));
  return paths;
}
