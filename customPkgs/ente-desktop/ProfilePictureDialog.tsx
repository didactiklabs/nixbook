/**
 * nixbook: the face that stands for a person, chosen among theirs. Ente only
 * lets it be chosen on a phone; it is the same choice, kept with the person and
 * synced (encrypted) like their name.
 */
import CheckIcon from "@mui/icons-material/Check";
import {
  CircularProgress,
  Dialog,
  DialogActions,
  DialogContent,
  DialogTitle,
  Stack,
  styled,
  Typography,
  useMediaQuery,
} from "@mui/material";
import { DialogCloseIconButton } from "ente-base/components/mui/DialogCloseIconButton";
import { FocusVisibleButton } from "ente-base/components/mui/FocusVisibleButton";
import type { ModalVisibilityProps } from "ente-base/components/utils/modal";
import { useBaseContext } from "ente-base/context";
import { facesOfPerson, setPersonPicture } from "ente-new/photos/services/ml";
import type {
  CGroupPerson,
  PreviewableFace,
} from "ente-new/photos/services/ml/people";
import React, { useEffect, useRef, useState } from "react";
import { FaceCropImageView } from "../PeopleList";
import { UnstyledButton } from "../UnstyledButton";

/** Faces shown at once: more are a click away. */
const pageSize = 120;

type ProfilePictureDialogProps = ModalVisibilityProps & {
  person: CGroupPerson;
};

export const ProfilePictureDialog: React.FC<ProfilePictureDialogProps> = ({
  open,
  onClose,
  person,
}) => {
  const { onGenericError } = useBaseContext();
  const isFullScreen = useMediaQuery("(max-width: 490px)");
  const [faces, setFaces] = useState<PreviewableFace[] | undefined>();
  const [count, setCount] = useState(pageSize);
  // The choice being saved: a face, or "" for the automatic one.
  const [saving, setSaving] = useState<string | undefined>();

  useEffect(() => {
    if (!open) return undefined;
    let didCancel = false;
    setFaces(undefined);
    setCount(pageSize);
    facesOfPerson(person).then(
      (found) => !didCancel && setFaces(found),
      (e: unknown) => {
        if (!didCancel) onGenericError(e);
      },
    );
    return () => {
      didCancel = true;
    };
    // Once at each opening: a sync meanwhile doesn't move the faces.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open]);

  const choose = async (faceID: string | undefined) => {
    if (saving !== undefined) return;
    setSaving(faceID ?? "");
    try {
      await setPersonPicture(person.id, faceID);
      onClose();
    } catch (e) {
      onGenericError(e);
    } finally {
      setSaving(undefined);
    }
  };

  return (
    <Dialog
      {...{ open, onClose }}
      fullWidth
      fullScreen={isFullScreen}
      slotProps={{ paper: { sx: { maxWidth: "660px" } } }}
    >
      <Stack direction="row" sx={{ justifyContent: "space-between", pr: 1 }}>
        <DialogTitle variant="h3" sx={{ pb: 1 }}>
          Profile picture
          <Typography variant="small" sx={{ color: "text.muted" }}>
            {person.name}
          </Typography>
        </DialogTitle>
        <DialogCloseIconButton {...{ onClose }} />
      </Stack>
      <DialogContent sx={{ minHeight: "40svh" }}>
        {!faces ? (
          <Stack sx={{ alignItems: "center", py: 6 }}>
            <CircularProgress size={28} />
          </Stack>
        ) : (
          <Faces>
            {faces.slice(0, count).map((face) => (
              <FaceButton
                key={face.faceID}
                face={face}
                isChosen={face.faceID == person.displayFaceID}
                isSaving={face.faceID == saving}
                onClick={() => void choose(face.faceID)}
              />
            ))}
          </Faces>
        )}
        {faces && faces.length > count && (
          <FocusVisibleButton
            color="secondary"
            fullWidth
            sx={{ mt: 2 }}
            onClick={() => setCount((n) => n + pageSize)}
          >
            Show more
          </FocusVisibleButton>
        )}
      </DialogContent>
      {person.cgroup.data.avatarFaceID && (
        <DialogActions>
          <FocusVisibleButton
            color="secondary"
            fullWidth
            disabled={saving !== undefined}
            onClick={() => void choose(undefined)}
          >
            Let Ente choose (their latest photo)
          </FocusVisibleButton>
        </DialogActions>
      )}
    </Dialog>
  );
};

interface FaceButtonProps {
  face: PreviewableFace;
  isChosen: boolean;
  isSaving: boolean;
  onClick: () => void;
}

/**
 * A face, cut out once it is in view: one never cut out on this computer needs
 * its photo fetched.
 */
const FaceButton: React.FC<FaceButtonProps> = ({
  face,
  isChosen,
  isSaving,
  onClick,
}) => {
  const ref = useRef<HTMLButtonElement | null>(null);
  const [seen, setSeen] = useState(false);

  useEffect(() => {
    const observer = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return;
      setSeen(true);
      observer.disconnect();
    });
    if (ref.current) observer.observe(ref.current);
    return () => observer.disconnect();
  }, []);

  return (
    <Face
      ref={ref}
      onClick={onClick}
      aria-label="Use this picture"
      aria-pressed={isChosen}
      className={isChosen ? "chosen" : ""}
    >
      {seen && <FaceCropImageView {...face} placeholderDimension={96} />}
      {isSaving ? (
        <Mark>
          <CircularProgress size={18} color="inherit" />
        </Mark>
      ) : (
        isChosen && (
          <Mark>
            <CheckIcon sx={{ fontSize: "20px" }} />
          </Mark>
        )
      )}
    </Face>
  );
};

const Faces = styled("div")`
  display: grid;
  grid-template-columns: repeat(auto-fill, 96px);
  justify-content: space-between;
  gap: 14px;
  padding: 4px;
`;

const Face = styled(UnstyledButton)(
  ({ theme }) => `
    position: relative;
    width: 96px;
    height: 96px;
    border-radius: 50%;
    background-color: ${theme.vars.palette.background.paper2};
    outline-offset: 2px;
    & > img {
        width: 100%;
        height: 100%;
        border-radius: 50%;
    }
    &:hover, &:focus-visible {
        outline: 2px solid ${theme.vars.palette.stroke.muted};
    }
    &.chosen {
        outline: 3px solid ${theme.vars.palette.accent.main};
    }
`,
);

const Mark = styled("div")(
  ({ theme }) => `
    position: absolute;
    right: 0;
    bottom: 0;
    width: 28px;
    height: 28px;
    display: flex;
    align-items: center;
    justify-content: center;
    border-radius: 50%;
    background-color: ${theme.vars.palette.accent.main};
    color: ${theme.vars.palette.accent.contrastText};
`,
);
