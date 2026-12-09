from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, scoped_requests
from apps.approvals.services.risk_scoring import assess_request_risk


def _serialize(assessment):
    return {
        "request_id": assessment.request_id,
        "score": assessment.score,
        "level": assessment.level,
        "factors": assessment.factors,
        "rationale": assessment.rationale,
        "recommended_action": assessment.recommended_action,
        "model_version": assessment.model_version,
        "assessed_at": assessment.assessed_at,
        "assessed_by_id": assessment.assessed_by_id,
    }


class RequestRiskAssessmentView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _request(self, request, pk):
        return scoped_requests(request.user).filter(pk=pk).first()

    def get(self, request, pk):
        document_request = self._request(request, pk)
        if not document_request:
            return Response({"detail": "Not found."}, status=404)
        assessment = getattr(document_request, "risk_assessment", None)
        if not assessment:
            assessment = assess_request_risk(document_request)
        return Response(_serialize(assessment))

    def post(self, request, pk):
        document_request = self._request(request, pk)
        if not document_request:
            return Response({"detail": "Not found."}, status=404)
        profile = getattr(request.user, "profile", None)
        if document_request.created_by_id != request.user.pk and profile.role not in {"ORG_ADMIN", "AUDITOR", "APPROVER"}:
            return Response({"detail": "You do not have permission to recalculate risk."}, status=403)
        return Response(_serialize(assess_request_risk(document_request, request.user)))
